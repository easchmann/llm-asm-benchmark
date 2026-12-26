.text
.globl cholesky
.type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
#
# Algorithm (Cholesky-Banachiewicz):
# Loop k from 0 to n-1:
#   Loop j from 0 to k-1:
#     s = A[k*n+j] minus sum of A[k*n+p]*A[j*n+p] for p from 0 to j-1
#     A[k*n+j] = s divided by A[j*n+j]
#   s = A[k*n+k] minus sum of A[k*n+p] squared for p from 0 to k-1
#   when s is not positive, return k+1
#   A[k*n+k] = sqrt(s)
# return 0 at the end

cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r15          # n
    movq %rsi, %r14          # A base pointer

    xorq %r12, %r12          # k = 0

.k_loop:
    cmpq %r15, %r12
    jge .done_zero

    movq %r12, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r14, %rax), %r13  # pointer to row k

    xorq %rbx, %rbx          # j = 0

.j_loop:
    cmpq %r12, %rbx
    jge .diag_step

    movq %rbx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r14, %rax), %rbp  # pointer to row j

    xorpd %xmm0, %xmm0       # accumulator
    xorq %rcx, %rcx          # p = 0

.inner_loop:
    cmpq %rbx, %rcx
    jge .inner_done
    movsd (%r13, %rcx, 8), %xmm1
    movsd (%rbp, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .inner_loop

.inner_done:
    movsd (%r13, %rbx, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd (%rbp, %rbx, 8), %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, (%r13, %rbx, 8)

    incq %rbx
    jmp .j_loop

.diag_step:
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx

.diag_inner_loop:
    cmpq %r12, %rcx
    jge .diag_inner_done
    movsd (%r13, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .diag_inner_loop

.diag_inner_done:
    movsd (%r13, %r12, 8), %xmm1
    subsd %xmm0, %xmm1

    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .fail

    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r13, %r12, 8)

    incq %r12
    jmp .k_loop

.fail:
    movq %r12, %rax
    incq %rax
    jmp .epilogue

.done_zero:
    xorq %rax, %rax

.epilogue:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size cholesky, .-cholesky
