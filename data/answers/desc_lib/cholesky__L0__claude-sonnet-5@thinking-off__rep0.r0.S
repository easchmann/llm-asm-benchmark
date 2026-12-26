# long cholesky(long n, double *A)
# rdi = n, rsi = A
# Returns 0 on success, j+1 on failure.

.globl cholesky
.type cholesky, @function

cholesky:
    # Registers:
    # r8  = n
    # r9  = A
    # r10 = j
    # xmm0 = d (accumulator)
    movq    %rdi, %r8
    movq    %rsi, %r9
    xorq    %r10, %r10          # j = 0

.Lj_loop:
    cmpq    %r8, %r10
    jge     .Ldone               # if j >= n, return 0

    # d = A[j*n + j]
    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %r10, %rax           # rax = j*n + j
    movsd   (%r9,%rax,8), %xmm0

    # k loop: for k in 0..j-1: d -= A[j*n+k]*A[j*n+k]
    movq    %r10, %rax
    imulq   %r8, %rax            # rax = j*n  (base offset for row j)
    xorq    %rcx, %rcx           # k = 0

.Lk_loop:
    cmpq    %r10, %rcx
    jge     .Lk_done
    leaq    (%rax,%rcx), %rdx    # rdx = j*n + k
    movsd   (%r9,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    # if (!(d > 0.0)) return j+1
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0         # d = sqrt(d)

    # A[j*n+j] = d
    movq    %r10, %rdx
    imulq   %r8, %rdx
    addq    %r10, %rdx
    movsd   %xmm0, (%r9,%rdx,8)

    # i loop: for i in j+1 .. n-1
    movq    %r10, %r11
    incq    %r11                 # i = j+1

.Li_loop:
    cmpq    %r8, %r11
    jge     .Li_done

    # s = A[i*n + j]
    movq    %r11, %rax
    imulq   %r8, %rax            # rax = i*n
    movq    %rax, %r12           # save i*n
    addq    %r10, %rax           # rax = i*n + j
    movsd   (%r9,%rax,8), %xmm3

    # k loop: for k in 0..j-1: s -= A[i*n+k]*A[j*n+k]
    movq    %r10, %rbx
    imulq   %r8, %rbx            # rbx = j*n
    xorq    %rcx, %rcx           # k=0

.Lk2_loop:
    cmpq    %r10, %rcx
    jge     .Lk2_done
    leaq    (%r12,%rcx), %rdx    # i*n+k
    movsd   (%r9,%rdx,8), %xmm1
    leaq    (%rbx,%rcx), %rdx    # j*n+k
    movsd   (%r9,%rdx,8), %xmm4
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm3
    incq    %rcx
    jmp     .Lk2_loop

.Lk2_done:
    # A[i*n+j] = s/d
    divsd   %xmm0, %xmm3
    movq    %r12, %rdx
    addq    %r10, %rdx           # i*n+j
    movsd   %xmm3, (%r9,%rdx,8)

    incq    %r11
    jmp     .Li_loop

.Li_done:
    incq    %r10
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r10), %rax
    ret

.Ldone:
    xorq    %rax, %rax
    ret

.size cholesky, .-cholesky
