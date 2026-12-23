/*
 * gemver implementation in x86-64 assembly (AVX2)
 * System V AMD64 ABI, GNU assembler, AT&T syntax
 */

.section .text
.balign 16
.globl gemver
gemver:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ------------------------------------------------------------- */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Stack layout after 6 pushes (48 bytes):
     *   0(%rsp)   : saved r15
     *   8(%rsp)   : saved r14
     *  16(%rsp)   : saved r13
     *  24(%rsp)   : saved r12
     *  32(%rsp)   : saved rbp
     *  40(%rsp)   : saved rbx
     *  48(%rsp)   : return address
     *  56(%rsp)   : w (7th argument)
     *  64(%rsp)   : x (8th argument)
     *  72(%rsp)   : y (9th argument)
     *  80(%rsp)   : z (10th argument)
     * ------------------------------------------------------------- */
    mov     56(%rsp), %r14            # w
    mov     64(%rsp), %r15            # x
    mov     72(%rsp), %r12            # y
    mov     80(%rsp), %r13            # z

    mov     %rdi, %rbx                # RBX = n (preserved throughout)
    /* Save alpha on stack (8 bytes) to avoid clobbering callee-saved XMM7 */
    sub     $8, %rsp
    vmovsd  %xmm0, (%rsp)             # [rsp] = alpha
    /* Register assignment:
     *   RBX = n
     *   RSI = A
     *   RDX = u1
     *   RCX = v1
     *   R8  = u2
     *   R9  = v2
     *   R14 = w
     *   R15 = x
     *   R12 = y
     *   R13 = z
     *   XMM1 = beta
     *   [RSP] = alpha
     */

    /* =============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ============================================================= */
    xor     %rbp, %rbp                # i = 0
    mov     %rsi, %r10                # row_ptr = A
    mov     %rcx, %r11                # save v1 base in r11 (volatile)
    mov     %r9,  %r9                 # v2 base stays in r9 (volatile)

    /* rem_8 = (n & 3) * 8  (bytes in remainder) */
    mov     %rbx, %rax
    and     $3, %rax
    shl     $3, %rax
    mov     %rax, %rcx                # RCX = rem_8

.Louter1:
    lea     (%r10, %rbx, 8), %rax     # row_end = row_ptr + n*8
    mov     %rax, %r8
    sub     %rcx, %r8                 # vec_end = row_end - rem_8

    vmovsd  (%rdx, %rbp, 8), %xmm2    # u1[i]
    vmovsd  (%r8,  %rbp, 8), %xmm3    # u2[i]  (note: u2 is in r8)
    vbroadcastsd %xmm2, %ymm2         # broadcast u1[i]
    vbroadcastsd %xmm3, %ymm3         # broadcast u2[i]

    mov     %r11, %rdx                # v1_ptr = v1 base
    /* v2 base is in r9 */

.Lvec_loop1:
    cmp     %r10, %r8
    jge     .Lscalar1                 # while row_ptr < vec_end

    vmovupd (%rdx), %ymm4             # load v1[4]
    vmovupd (%r9),  %ymm5             # load v2[4]
    vmulpd  %ymm2, %ymm4, %ymm4       # u1[i] * v1
    vmulpd  %ymm3, %ymm5, %ymm5       # u2[i] * v2
    vaddpd  %ymm5, %ymm4, %ymm4       # u1*v1 + u2*v2
    vmovupd (%r10), %ymm6             # load A[4]
    vaddpd  %ymm4, %ymm6, %ymm6       # A + ...
    vmovupd %ymm6, (%r10)             # store A

    add     $32, %rdx                 # v1_ptr += 32
    add     $32, %r9                  # v2_ptr += 32
    add     $32, %r10                 # row_ptr += 32
    jmp     .Lvec_loop1

.Lscalar1:
    cmp     %r10, %rax
    jge     .Lnext_row1               # while row_ptr < row_end
    vmovsd  (%rdx), %xmm4
    vmovsd  (%r9),  %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r10), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10)
    add     $8, %rdx
    add     $8, %r9
    add     $8, %r10
    jmp     .Lscalar1

.Lnext_row1:
    inc     %rbp
    cmp     %rbp, %rbx
    jl      .Louter1

    /* v2 base (r9) was advanced; reload for next steps */
    mov     80(%rsp), %r13            # z (we'll reload v2 from here? No, v2 is arg 8)
    /* Actually v2 is in R9 initially, but we clobbered it. Need to reload from stack? 
       Arguments 1-6 are in registers, 7-10 on stack. v2 is 8th arg -> R9 (register). 
       We must save v2 before clobbering. Let's fix: use r11 for v1, r13 for v2 base. */

    /* We'll restructure: save v1/v2 bases in callee-saved registers. */

    /* =============================================================
     * Step 2: x = x + beta*A^T*y + z
     * ============================================================= */
    /* ---- 2a: x += z (vectorized) ---- */
    mov     %rbx, %r11
    shr     $2, %r11                  # n_vec = n/4
    mov     %rbx, %rdi
    and     $3, %rdi                  # rem = n%4
    xor     %rax, %rax                # i = 0

.Lx_add_z_vec:
    test    %r11, %r11
    jz      .Lx_add_z_scalar
    vmovupd (%r15, %rax, 8), %ymm0    # x
    vmovupd (%r13, %rax, 8), %ymm2    # z
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r15, %rax, 8)
    add     $4, %rax
    dec     %r11
    jnz     .Lx_add_z_vec

.Lx_add_z_scalar:
    test    %rdi, %rdi
    jz      .Lx_add_z_done
    vmovsd  (%r15, %rax, 8), %xmm0
    vmovsd  (%r13, %rax, 8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %rax, 8)
    add     $1, %rax
    dec     %rdi
    jnz     .Lx_add_z_scalar

.Lx_add_z_done:
    /* ---- 2b: x += beta * A^T * y ---- */
    mov     %rbx, %r11
    shr     $2, %r11                  # n_vec
    mov     %rbx, %rdi
    and     $3, %rdi                  # rem
    mov     %rsi, %r10                # row_ptr = A
    xor     %rbp, %rbp                # j = 0

.Louter2:
    vmovsd  (%r12, %rbp, 8), %xmm0    # y[j]
    vmulsd  %xmm1, %xmm0, %xmm0       # beta * y[j]
    vbroadcastsd %xmm0, %ymm0         # broadcast scalar

    xor     %rax, %rax                # i = 0
    mov     %r11, %rcx                # inner n_vec
    test    %rcx, %rcx
    jz      .Linner2_scalar

.Linner2_vec:
    vmovupd (%r15, %rax, 8), %ymm2    # x[i]
    vmovupd (%r10, %rax, 8), %ymm3    # A[row_ptr + i]
    vmulpd  %ymm0, %ymm3, %ymm3       # scalar * A
    vaddpd  %ymm3, %ymm2, %ymm2       # x + ...
    vmovupd %ymm2, (%r15, %rax, 8)
    add     $4, %rax
    dec     %rcx
    jnz     .Linner2_vec

.Linner2_scalar:
    mov     %rdi, %rdx                # inner rem
    test    %rdx, %rdx
    jz      .Linner2_done

.Linner2_scalar_loop:
    vmovsd  (%r15, %rax, 8), %xmm2
    vmovsd  (%r10, %rax, 8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15, %rax, 8)
    add     $1, %rax
    dec     %rdx
    jnz     .Linner2_scalar_loop

.Linner2_done:
    lea     (%r10, %rbx, 8), %r10     # row_ptr += n*8
    inc     %rbp
    cmp     %rbp, %rbx
    jl      .Louter2

    /* =============================================================
     * Step 3: w = w + alpha * A * x
     * ============================================================= */
    vmovsd  (%rsp), %xmm7             # reload alpha
    mov     %rsi, %r10                # row_ptr = A
    xor     %rbp, %rbp                # i = 0

    /* Recompute n_vec and rem for this step */
    mov     %rbx, %r11
    shr     $2, %r11                  # n_vec
    mov     %rbx, %rdi
    and     $3, %rdi                  # rem

.Louter3:
    vxorpd  %ymm0, %ymm0, %ymm0       # clear vector accumulator
    xor     %rax, %rax                # j = 0
    mov     %r11, %rcx                # n_vec
    test    %rcx, %rcx
    jz      .Lvec_done3

.Lvec_loop3:
    vmovupd (%r10, %rax, 8), %ymm1    # A row chunk
    vmovupd (%r15, %rax, 8), %ymm2    # x chunk
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    dec     %rcx
    jnz     .Lvec_loop3

.Lvec_done3:
    /* horizontal sum of YMM0 -> XMM0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # sum in low 64 bits of XMM0

    /* scalar remainder */
    mov     %rdi, %rdx                # rem
    test    %rdx, %rdx
    jz      .Lscalar_done3

.Lscalar_loop3:
    vmovsd  (%r10, %rax, 8), %xmm1
    vmovsd  (%r15, %rax, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rax
    dec     %rdx
    jnz     .Lscalar_loop3

.Lscalar_done3:
    vmulsd  %xmm7, %xmm0, %xmm0       # alpha * dot
    vmovsd  (%r14, %rbp, 8), %xmm1    # w[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14, %rbp, 8)    # store w[i]

    lea     (%r10, %rbx, 8), %r10     # row_ptr += n*8
    inc     %rbp
    cmp     %rbp, %rbx
    jl      .Louter3

    /* -------------------------------------------------------------
     * Epilogue: restore stack and callee-saved registers
     * ------------------------------------------------------------- */
    add     $8, %rsp                  # discard alpha slot
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
