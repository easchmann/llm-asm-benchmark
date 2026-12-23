.globl mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move size arguments into callee-saved registers */
    movq %rdi, %r12       /* ni */
    movq %rsi, %r13       /* nj */
    movq %rdx, %r14       /* nk */
    movq %rcx, %r15       /* nl */
    movq %r8,  %rbx       /* nm */
    /* %r9 = E (output of first multiply, input to third) */

    /* Stack layout after 6 pushes (rsp points to saved r15):
     * rsp+0   : saved r15
     * rsp+8   : saved r14
     * rsp+16  : saved r13
     * rsp+24  : saved r12
     * rsp+32  : saved rbp
     * rsp+40  : saved rbx
     * rsp+48  : return address
     * rsp+56  : A
     * rsp+64  : B
     * rsp+72  : F
     * rsp+80  : C
     * rsp+88  : D
     * rsp+96  : G
     */

    /* ============================================================
     * First multiplication: E = A * B
     * A: ni x nk, B: nk x nj, E: ni x nj
     * Registers:
     *   r12 = ni (M), r14 = nk (K), r13 = nj (N)
     *   r10 = A, r11 = B, r9 = E
     *   r8  = N8 (nj*8)
     *   rax = i, rcx = k, rdx = j
     *   rsi = row_A, rdi = B_base_k, rbp = row_C
     * ============================================================ */
    movq 56(%rsp), %r10     /* A */
    movq 64(%rsp), %r11     /* B */

    movq %r13, %r8
    shlq $3, %r8            /* r8 = nj * 8 */

    movl %r13d, %eax
    andl $3, %eax
    movl %eax, -8(%rsp)     /* rem1 = nj & 3 */

    xorq %rax, %rax         /* i = 0 */
.Li_loop1:
    /* row_A = A + i * nk * 8 */
    movq %rax, %rsi
    imulq %r14, %rsi
    shlq $3, %rsi
    addq %r10, %rsi

    /* row_C = E + i * nj * 8 */
    movq %rax, %rbp
    imulq %r13, %rbp
    shlq $3, %rbp
    addq %r9, %rbp

    xorq %rdx, %rdx         /* j = 0 */
.Lj_loop1_vec:
    cmpq %r13, %rdx
    jge .Lj_loop1_rem

    vxorpd %ymm0, %ymm0, %ymm0    /* accumulator = 0 */

    /* B_base_k = B + j * 8 */
    movq %r11, %rdi
    leaq (%rdi,%rdx,8), %rdi

    xorq %rcx, %rcx         /* k = 0 */
.Lk_loop1:
    cmpq %r14, %rcx
    jge .Lk_done1

    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq %r8, %rdi          /* B_base_k += nj*8 */
    incq %rcx
    jmp .Lk_loop1

.Lk_done1:
    vmovupd %ymm0, (%rbp,%rdx,8)

    addq $4, %rdx
    jmp .Lj_loop1_vec

.Lj_loop1_rem:
    movl -8(%rsp), %ecx     /* rem1 */
    testl %ecx, %ecx
    jz .Li_next1

    movq %r13, %rdx
    subq %rcx, %rdx         /* j = nj - rem1 */
.Lrem_loop1:
    cmpq %r13, %rdx
    jge .Li_next1

    vxorpd %xmm0, %xmm0, %xmm0

    movq %r11, %rdi
    leaq (%rdi,%rdx,8), %rdi

    xorq %rcx, %rcx
.Lk_loop1_rem:
    cmpq %r14, %rcx
    jge .Lk_done1_rem

    vmovsd (%rsi,%rcx,8), %xmm1
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq %r8, %rdi
    incq %rcx
    jmp .Lk_loop1_rem

.Lk_done1_rem:
    vmovsd %xmm0, (%rbp,%rdx,8)

    incq %rdx
    jmp .Lrem_loop1

.Li_next1:
    incq %rax
    cmpq %r12, %rax
    jl .Li_loop1

    /* ============================================================
     * Second multiplication: F = C * D
     * C: nj x nm, D: nm x nl, F: nj x nl
     * Registers:
     *   r13 = nj (M), rbx = nm (K), r15 = nl (N)
     *   r10 = C, r11 = D, r8 = F
     *   r14 = N8 (nl*8)
     *   rax = i, rcx = k, rdx = j
     *   rsi = row_A, rdi = B_base_k, rbp = row_C
     * ============================================================ */
    movq 72(%rsp), %r8      /* F (output) */
    movq 80(%rsp), %r10     /* C */
    movq 88(%rsp), %r11     /* D */

    movq %r15, %r14
    shlq $3, %r14           /* r14 = nl * 8 */

    movl %r15d, %eax
    andl $3, %eax
    movl %eax, -16(%rsp)    /* rem2 = nl & 3 */

    xorq %rax, %rax         /* i = 0 */
.Li_loop2:
    /* row_A = C + i * nm * 8 */
    movq %rax, %rsi
    imulq %rbx, %rsi
    shlq $3, %rsi
    addq %r10, %rsi

    /* row_C = F + i * nl * 8 */
    movq %rax, %rbp
    imulq %r15, %rbp
    shlq $3, %rbp
    addq %r8, %rbp

    xorq %rdx, %rdx         /* j = 0 */
.Lj_loop2_vec:
    cmpq %r15, %rdx
    jge .Lj_loop2_rem

    vxorpd %ymm0, %ymm0, %ymm0

    movq %r11, %rdi
    leaq (%rdi,%rdx,8), %rdi

    xorq %rcx, %rcx         /* k = 0 */
.Lk_loop2:
    cmpq %rbx, %rcx
    jge .Lk_done2

    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq %r14, %rdi
    incq %rcx
    jmp .Lk_loop2

.Lk_done2:
    vmovupd %ymm0, (%rbp,%rdx,8)

    addq $4, %rdx
    jmp .Lj_loop2_vec

.Lj_loop2_rem:
    movl -16(%rsp), %ecx    /* rem2 */
    testl %ecx, %ecx
    jz .Li_next2

    movq %r15, %rdx
    subq %rcx, %rdx         /* j = nl - rem2 */
.Lrem_loop2:
    cmpq %r15, %rdx
    jge .Li_next2

    vxorpd %xmm0, %xmm0, %xmm0

    movq %r11, %rdi
    leaq (%rdi,%rdx,8), %rdi

    xorq %rcx, %rcx
.Lk_loop2_rem:
    cmpq %rbx, %rcx
    jge .Lk_done2_rem

    vmovsd (%rsi,%rcx,8), %xmm1
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq %r14, %rdi
    incq %rcx
    jmp .Lk_loop2_rem

.Lk_done2_rem:
    vmovsd %xmm0, (%rbp,%rdx,8)

    incq %rdx
    jmp .Lrem_loop2

.Li_next2:
    incq %rax
    cmpq %r13, %rax
    jl .Li_loop2

    /* ============================================================
     * Third multiplication: G = E * F
     * E: ni x nj, F: nj x nl, G: ni x nl
     * Registers:
     *   r12 = ni (M), r13 = nj (K), r15 = nl (N)
     *   r9 = E, r8 = F, r10 = G
     *   r14 = N8 (nl*8)
     *   rax = i, rcx = k, rdx = j
     *   rsi = row_A, rdi = B_base_k, rbp = row_C
     * ============================================================ */
    movq 96(%rsp), %r10     /* G */

    /* r14 already holds nl*8 from previous step, but recompute for safety */
    movq %r15, %r14
    shlq $3, %r14

    /* rem3 = nl & 3 (same as rem2, stored at -16(%rsp)) */

    xorq %rax, %rax         /* i = 0 */
.Li_loop3:
    /* row_A = E + i * nj * 8 */
    movq %rax, %rsi
    imulq %r13, %rsi
    shlq $3, %rsi
    addq %r9, %rsi

    /* row_C = G + i * nl * 8 */
    movq %rax, %rbp
    imulq %r15, %rbp
    shlq $3, %rbp
    addq %r10, %rbp

    xorq %rdx, %rdx         /* j = 0 */
.Lj_loop3_vec:
    cmpq %r15, %rdx
    jge .Lj_loop3_rem

    vxorpd %ymm0, %ymm0, %ymm0

    movq %r8, %rdi
    leaq (%rdi,%rdx,8), %rdi

    xorq %rcx, %rcx         /* k = 0 */
.Lk_loop3:
    cmpq %r13, %rcx
    jge .Lk_done3

    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq %r14, %rdi
    incq %rcx
    jmp .Lk_loop3

.Lk_done3:
    vmovupd %ymm0, (%rbp,%rdx,8)

    addq $4, %rdx
    jmp .Lj_loop3_vec

.Lj_loop3_rem:
    movl -16(%rsp), %ecx    /* rem3 = nl & 3 */
    testl %ecx, %ecx
    jz .Li_next3

    movq %r15, %rdx
    subq %rcx, %rdx         /* j = nl - rem3 */
.Lrem_loop3:
    cmpq %r15, %rdx
    jge .Li_next3

    vxorpd %xmm0, %xmm0, %xmm0

    movq %r8, %rdi
    leaq (%rdi,%rdx,8), %rdi

    xorq %rcx, %rcx
.Lk_loop3_rem:
    cmpq %r13, %rcx
    jge .Lk_done3_rem

    vmovsd (%rsi,%rcx,8), %xmm1
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq %r14, %rdi
    incq %rcx
    jmp .Lk_loop3_rem

.Lk_done3_rem:
    vmovsd %xmm0, (%rbp,%rdx,8)

    incq %rdx
    jmp .Lrem_loop3

.Li_next3:
    incq %rax
    cmpq %r12, %rax
    jl .Li_loop3

    /* Restore callee-saved registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
