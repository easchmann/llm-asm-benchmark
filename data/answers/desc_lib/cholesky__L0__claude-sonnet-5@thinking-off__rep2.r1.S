.text
.globl cholesky
.type cholesky,@function

# long cholesky(long n, double *A)
# rdi = n, rsi = A

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Lreturn0

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # A

    xorq    %rbx, %rbx        # j = 0

.Lj_loop:
    cmpq    %r15, %rbx
    jge     .Lreturn0

    # d = A[j*n + j]
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax        # j*n + j
    leaq    (%r14,%rax,8), %r12   # r12 = addr of A[j*n+j]
    movsd   (%r12), %xmm0     # d

    # row base for row j
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r13   # r13 = addr of A[j*n]

    xorq    %rcx, %rcx        # k = 0
.Lk_loop1:
    cmpq    %rbx, %rcx
    jge     .Lk_done1
    movsd   (%r13,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1
.Lk_done1:

    # check if d is positive; if not, fail
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0      # d = sqrt(d)
    movsd   %xmm0, (%r12)     # store diagonal

    # i loop: i = j+1 .. n-1
    leaq    1(%rbx), %r8      # i
.Li_loop:
    cmpq    %r15, %r8
    jge     .Li_done

    # row base for row i
    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r9   # r9 = addr of A[i*n]

    movsd   (%r9,%rbx,8), %xmm3   # s = A[i*n + j]

    xorq    %rcx, %rcx            # k = 0
.Lk_loop2:
    cmpq    %rbx, %rcx
    jge     .Lk_done2
    movsd   (%r9,%rcx,8), %xmm4   # A[i*n+k]
    movsd   (%r13,%rcx,8), %xmm5  # A[j*n+k]
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    incq    %rcx
    jmp     .Lk_loop2
.Lk_done2:

    divsd   %xmm0, %xmm3          # s divided by d
    movsd   %xmm3, (%r9,%rbx,8)   # store result

    incq    %r8
    jmp     .Li_loop
.Li_done:

    incq    %rbx
    jmp     .Lj_loop

.Lfail:
    leaq    1(%rbx), %rax
    jmp     .Lepilogue

.Lreturn0:
    xorq    %rax, %rax

.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size cholesky,.-cholesky
