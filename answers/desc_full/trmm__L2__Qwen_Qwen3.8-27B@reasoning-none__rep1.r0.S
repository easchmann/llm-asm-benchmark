/* trmm: B = alpha * A^T * B
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V x86-64 calling convention:
 *   %rdi = m
 *   %rsi = n
 *   %rdx = alpha (double)
 *   %rcx = A
 *   %r8  = B
 */

    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movapd  %xmm0, %xmm0        # clear (not needed, but alpha is in %rdx)
    movq    %rdx, %rax          # rax = alpha bits
    movq    %rax, %xmm0         # xmm0 = alpha (low 64 bits)
    movq    %rcx, %r13          # A
    movq    %r8, %r14           # B

    # Quick exit if m or n is 0 (though problem says >= 1)
    cmpq    $0, %rbx
    jle     .Ldone
    cmpq    $0, %r12
    jle     .Ldone

    # i = 0
    xorq    %r15, %r15

.Louter:
    # i = %r15
    # j = 0
    xorq    %r9, %r9

.Lj_loop:
    # Compute B[i,j] address: B + (i*n + j) * 8
    movq    %r15, %rax
    imulq   %r12, %rax          # rax = i*n
    addq    %r9, %rax           # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[i,j]

    # Load B[i,j] as accumulator
    movsd   (%rax), %xmm1

    # k = i+1
    movq    %r15, %r10
    incq    %r10

.Lk_loop:
    cmpq    %rbx, %r10
    jge     .Lk_done

    # A[k,i]: A + (k*m + i) * 8
    movq    %r10, %r11
    imulq   %rbx, %r11          # r11 = k*m
    addq    %r15, %r11          # r11 = k*m + i
    leaq    (%r13, %r11, 8), %r11  # r11 = &A[k,i]
    movsd   (%r11), %xmm2       # xmm2 = A[k,i]

    # B[k,j]: B + (k*n + j) * 8
    movq    %r10, %rax
    imulq   %r12, %rax          # rax = k*n
    addq    %r9, %rax           # rax = k*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[k,j]
    movsd   (%rax), %xmm3       # xmm3 = B[k,j]

    # Accumulate: xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r10
    jmp     .Lk_loop

.Lk_done:
    # xmm1 = B[i,j] + sum
    mulsd   %xmm0, %xmm1        # *= alpha

    # Store back to B[i,j]
    movq    %r15, %rax
    imulq   %r12, %rax          # rax = i*n
    addq    %r9, %rax           # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[i,j]
    movsd   %xmm1, (%rax)

    incq    %r9
    cmpq    %r12, %r9
    jl      .Lj_loop

    # i++
    incq    %r15
    cmpq    %rbx, %r15
    jl      .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
