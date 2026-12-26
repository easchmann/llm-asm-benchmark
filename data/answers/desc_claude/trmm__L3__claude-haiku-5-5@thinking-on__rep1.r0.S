    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# For i = 0..m-1 (top to bottom):
#   B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
# Rows k>i are still unmodified when row i is processed, so this is in-place safe.

trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdi, %r8              # r8  = m
    movq  %rsi, %r9              # r9  = n
    movq  %r9,  %r10
    shlq  $3,   %r10             # r10 = row stride of B in bytes (n*8)
    movq  %r8,  %r11
    shlq  $3,   %r11             # r11 = row stride of A in bytes (m*8)

    movq  %r9,  %rdi
    andq  $-2,  %rdi
    shlq  $3,   %rdi             # rdi = byte limit for the 2-wide loop ((n & ~1)*8)

    unpcklpd %xmm0, %xmm0        # xmm0 = {alpha, alpha}

    xorl  %r12d, %r12d           # r12 = i
    movq  %rcx, %r13             # r13 = &B[i][0]
    movq  %rdx, %r14             # r14 = &A[i][i]

outer:
    cmpq  %r8, %r12
    jge   all_done

    leaq  1(%r12), %rax          # rax = k = i+1
    movq  %r14, %rbx
    addq  %r11, %rbx             # rbx = &A[k][i]  (k = i+1)
    movq  %r13, %rbp
    addq  %r10, %rbp             # rbp = &B[k][0]  (k = i+1)

kloop:
    cmpq  %r8, %rax
    jge   kdone

    movsd (%rbx), %xmm1          # a = A[k][i]
    unpcklpd %xmm1, %xmm1        # xmm1 = {a, a}

    xorl  %ecx, %ecx             # byte offset along row
vloop:
    cmpq  %rdi, %rcx
    jge   vdone
    movupd (%rbp,%rcx), %xmm2    # B[k][j..j+1]
    mulpd %xmm1, %xmm2
    movupd (%r13,%rcx), %xmm3    # B[i][j..j+1]
    addpd %xmm2, %xmm3
    movupd %xmm3, (%r13,%rcx)
    addq  $16, %rcx
    jmp   vloop
vdone:
    cmpq  %r10, %rcx
    jge   sdone
    movsd (%rbp,%rcx), %xmm2     # scalar tail (n odd)
    mulsd %xmm1, %xmm2
    movsd (%r13,%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r13,%rcx)
sdone:
    addq  %r11, %rbx             # next k: A[k+1][i]
    addq  %r10, %rbp             # next k: B row k+1
    incq  %rax
    jmp   kloop

kdone:
    # Scale row i by alpha
    xorl  %ecx, %ecx
svloop:
    cmpq  %rdi, %rcx
    jge   svdone
    movupd (%r13,%rcx), %xmm2
    mulpd %xmm0, %xmm2
    movupd %xmm2, (%r13,%rcx)
    addq  $16, %rcx
    jmp   svloop
svdone:
    cmpq  %r10, %rcx
    jge   row_done
    movsd (%r13,%rcx), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%rcx)

row_done:
    incq  %r12
    addq  %r10, %r13             # &B[i+1][0]
    addq  %r11, %r14            # &A[i+1][i] ...
    addq  $8, %r14              # ... = &A[i+1][i+1]
    jmp   outer

all_done:
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
