.text
.globl gemm
.type gemm, @function
gemm:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in non‑volatile registers */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %rbx          /* C */
    movq %r8, %rbp           /* A */
    movq %r9, %r15           /* B */

    /* Broadcast beta to ymm3 for vector scaling */
    vbroadcastsd %xmm1, %ymm3

    /* vec_len = nj / 4 * 4 */
    movq %r13, %rax
    shrq $2, %rax
    shlq $2, %rax
    movq %rax, %r11

    /* i = 0 */
    xorq %r10, %r10

.Li_loop:
    cmpq %r12, %r10
    jge .Lend

    /* row_C = C + i*nj*8 */
    movq %r10, %rcx
    imulq %r13, %rcx
    leaq (%rbx,%rcx,8), %rsi

    /* row_A = A + i*nk*8 */
    movq %r10, %rcx
    imulq %r14, %rcx
    leaq (%rbp,%rcx,8), %rdi

    /* Scale C row by beta, vector part */
    xorq %rcx, %rcx
    cmpq %r11, %rcx
    jge .Lscale_rem
.Lscale_vec:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    cmpq %r11, %rcx
    jl .Lscale_vec

.Lscale_rem:
    movq %r11, %rcx
    cmpq %r13, %rcx
    jge .Lscale_done
.Lscale_rem_loop:
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rsi,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lscale_rem_loop

.Lscale_done:

    /* k = 0 */
    xorq %r8, %r8
.Lk_loop:
    cmpq %r14, %r8
    jge .Lk_done

    /* factor = alpha * A[i*nk + k] */
    movsd (%rdi,%r8,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* B_row = B + k*nj*8 */
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9

    /* Inner j vector loop */
    xorq %rcx, %rcx
    cmpq %r11, %rcx
    jge .Lk_rem
.Lk_vec:
    vmovupd (%rsi,%rcx,8), %ymm3   /* C */
    vmovupd (%r9,%rcx,8), %ymm4    /* B */
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    addq $4, %rcx
    cmpq %r11, %rcx
    jl .Lk_vec

.Lk_rem:
    movq %r11, %rcx
    cmpq %r13, %rcx
    jge .Lk_done_inner
.Lk_rem_loop:
    movsd (%rsi,%rcx,8), %xmm3
    movsd (%r9,%rcx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rsi,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lk_rem_loop

.Lk_done_inner:
    incq %r8
    jmp .Lk_loop

.Lk_done:
    incq %r10
    jmp .Li_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gemm, .-gemm
