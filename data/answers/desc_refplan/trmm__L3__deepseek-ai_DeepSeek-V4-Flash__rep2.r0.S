/* trmm: B = alpha * (A^T * B)  with A unit lower triangular */
.globl trmm
.text

trmm:
    pushq %rbx
    pushq %r12

    /* Broadcast alpha to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* r12 = n & -4  (number of full 4-element vectors) */
    movq %rsi, %r12
    andq $-4, %r12

    /* r9 = i = 0 */
    xorq %r9, %r9

.Lrow_loop:
    cmpq %rdi, %r9
    jge .Ldone

    /* r10 = B + 8*n*i  (pointer to row i of B) */
    movq %r9, %r10
    imulq %rsi, %r10
    leaq (%rcx,%r10,8), %r10

    /* k loop: k = i+1 .. m-1 */
    leaq 1(%r9), %r11       /* k = i+1 */
    cmpq %rdi, %r11
    jge .Lscale_row

.Lk_loop:
    /* rax = A + 8*(k*m + i) */
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%rdx,%rax,8), %rax

    /* broadcast A[k][i] */
    vbroadcastsd (%rax), %ymm2

    /* r8 = B + 8*n*k */
    movq %r11, %r8
    imulq %rsi, %r8
    leaq (%rcx,%r8,8), %r8

    /* vector part: j = 0 .. r12-1 step 4 */
    xorq %rbx, %rbx
    cmpq %r12, %rbx
    jge .Lscalar_tail

.Lvector_loop:
    vmovupd (%r10,%rbx,8), %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvector_loop

.Lscalar_tail:
    /* scalar part: j = r12 .. n-1 */
    cmpq %rsi, %rbx
    jge .Lk_next
.Lscalar_loop:
    movsd (%r10,%rbx,8), %xmm3
    movsd (%r8,%rbx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r10,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscalar_loop

.Lk_next:
    incq %r11
    cmpq %rdi, %r11
    jl .Lk_loop

.Lscale_row:
    /* scale row i by alpha */
    xorq %rbx, %rbx
    cmpq %r12, %rbx
    jge .Lscale_scalar

.Lscale_vec:
    vmovupd (%r10,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vec

.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lrow_next
.Lscale_scalar_loop:
    movsd (%r10,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r10,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscale_scalar_loop

.Lrow_next:
    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
