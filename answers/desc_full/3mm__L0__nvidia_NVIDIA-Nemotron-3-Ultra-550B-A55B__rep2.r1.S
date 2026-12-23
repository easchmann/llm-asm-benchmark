.section .text
.globl mm3
.type mm3, @function

/* Matrix multiplication kernel macro.
 * Arguments:
 *   \prefix - unique label prefix for this invocation
 * Expects in registers:
 *   %r8  = M (rows of A and C)
 *   %r9  = N (cols of B and C)
 *   %r10 = K (cols of A, rows of B)
 *   %rbx = A_base
 *   %r12 = B_base
 *   %r13 = C_base
 * Uses caller-saved registers: %rax, %rcx, %rdx, %rsi, %rdi, %r11, %r14, %ymm0-2, %xmm0-1
 * Uses callee-saved %r14 as temporary (saved by function prologue).
 */
.macro MATMUL prefix
\prefix\()i_loop:
    xor %rsi, %rsi                # i = 0
\prefix\()i_loop_begin:
    cmp %r8, %rsi                 # compare i with M
    jge \prefix\()i_loop_end

    /* Compute A_row = A_base + i * K * 8 */
    mov %rsi, %rax
    imul %r10, %rax               # %rax = i * K
    shl $3, %rax                  # *8
    add %rbx, %rax                # A_row

    /* Compute C_row = C_base + i * N * 8 */
    mov %rsi, %rdx
    imul %r9, %rdx                # %rdx = i * N
    shl $3, %rdx
    add %r13, %rdx                # C_row

    /* Zero C_row (vectorized for full vectors, scalar for remainder) */
    mov %r9, %r14
    and $~3, %r14                 # %r14 = N rounded down to multiple of 4
    xor %r11, %r11                # j = 0
\prefix\()zero_vec:
    cmp %r14, %r11
    jge \prefix\()zero_rem
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11,8)
    add $4, %r11
    jmp \prefix\()zero_vec
\prefix\()zero_rem:
    cmp %r9, %r11
    jge \prefix\()k_loop
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%r11,8)
    inc %r11
    jmp \prefix\()zero_rem

\prefix\()k_loop:
    xor %rdi, %rdi                # k = 0
\prefix\()k_loop_begin:
    cmp %r10, %rdi
    jge \prefix\()k_loop_end

    /* Load a = A[A_row + k*8] and broadcast */
    vmovsd (%rax,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Compute B_row = B_base + k * N * 8 */
    mov %rdi, %rcx
    imul %r9, %rcx
    shl $3, %rcx
    add %r12, %rcx                # B_row in %rcx

    /* Inner j loop vectorized */
    xor %r11, %r11                # j = 0
\prefix\()j_vec:
    cmp %r14, %r11                # compare with vector limit
    jge \prefix\()j_rem
    vmovupd (%rcx,%r11,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)
    add $4, %r11
    jmp \prefix\()j_vec

\prefix\()j_rem:
    cmp %r9, %r11
    jge \prefix\()k_next
    vmovsd (%rcx,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r11,8)
    inc %r11
    jmp \prefix\()j_rem

\prefix\()k_next:
    inc %rdi
    jmp \prefix\()k_loop_begin
\prefix\()k_loop_end:

    inc %rsi
    jmp \prefix\()i_loop_begin
\prefix\()i_loop_end:
.endm


mm3:
    /* Prologue: set up frame and save callee-saved registers */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp                # space for 12 parameters (5 sizes + 7 pointers)

    /* Save register arguments (first 6) */
    mov %rdi, -8(%rbp)           # ni
    mov %rsi, -16(%rbp)          # nj
    mov %rdx, -24(%rbp)          # nk
    mov %rcx, -32(%rbp)          # nl
    mov %r8,  -40(%rbp)          # nm
    mov %r9,  -48(%rbp)          # E

    /* Save stack arguments (7th to 13th) */
    mov 16(%rbp), %rax           # A
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax           # B
    mov %rax, -64(%rbp)
    mov 32(%rbp), %rax           # F
    mov %rax, -72(%rbp)
    mov 40(%rbp), %rax           # C
    mov %rax, -80(%rbp)
    mov 48(%rbp), %rax           # D
    mov %rax, -88(%rbp)
    mov 56(%rbp), %rax           # G
    mov %rax, -96(%rbp)

    /* ===== 1) E = A * B ===== */
    mov -8(%rbp),  %r8           # M = ni
    mov -16(%rbp), %r9           # N = nj
    mov -24(%rbp), %r10          # K = nk
    mov -56(%rbp), %rbx          # A_base
    mov -64(%rbp), %r12          # B_base
    mov -48(%rbp), %r13          # C_base (E)
    MATMUL m1_

    /* ===== 2) F = C * D ===== */
    mov -16(%rbp), %r8           # M = nj
    mov -32(%rbp), %r9           # N = nl
    mov -40(%rbp), %r10          # K = nm
    mov -80(%rbp), %rbx          # A_base = C
    mov -88(%rbp), %r12          # B_base = D
    mov -72(%rbp), %r13          # C_base = F
    MATMUL m2_

    /* ===== 3) G = E * F ===== */
    mov -8(%rbp),  %r8           # M = ni
    mov -32(%rbp), %r9           # N = nl
    mov -16(%rbp), %r10          # K = nj
    mov -48(%rbp), %rbx          # A_base = E
    mov -72(%rbp), %r12          # B_base = F
    mov -96(%rbp), %r13          # C_base = G
    MATMUL m3_

    /* Epilogue */
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    vzeroupper
    ret

.size mm3, .-mm3
