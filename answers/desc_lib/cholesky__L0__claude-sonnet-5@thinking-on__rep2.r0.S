    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n
#   rsi = A
#
# Register usage:
#   r8  = j
#   r9  = j*n
#   r10 = i
#   r11 = i*n
#   rcx = k
#   rax = scratch (address/offset computation)
#   rdx = persistent address of the element being updated this round
#   xmm0 = d (the pivot value / its sqrt)
#   xmm1 = accumulator (s or partial sum)
#   xmm2,xmm3 = scratch

cholesky:
    xorq    %r8, %r8            # j = 0
    xorq    %r9, %r9            # jn = j*n = 0

.Louter:
    cmpq    %rdi, %r8
    jge     .Lret0

    # addr of A[j*n+j]
    leaq    (%r9,%r8), %rax
    leaq    (%rsi,%rax,8), %rdx
    movsd   (%rdx), %xmm0       # d = A[j*n+j]

    xorq    %rcx, %rcx          # k = 0
.Ld_loop:
    cmpq    %r8, %rcx
    jge     .Ld_done
    leaq    (%r9,%rcx), %rax
    leaq    (%rsi,%rax,8), %rax     # &A[j*n+k]
    movsd   (%rax), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ld_loop
.Ld_done:

    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0        # compare d to 0.0
    jbe     .Lfail              # fail if !(d > 0.0)

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rdx)       # store sqrt(d) back into A[j*n+j]

    # i loop: i = j+1 .. n-1
    leaq    1(%r8), %r10
    movq    %r9, %r11
    addq    %rdi, %r11          # in = (j+1)*n

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Lnextj

    leaq    (%r11,%r8), %rax
    leaq    (%rsi,%rax,8), %rdx     # &A[i*n+j]
    movsd   (%rdx), %xmm1           # s = A[i*n+j]

    xorq    %rcx, %rcx              # k = 0
.Lk_loop:
    cmpq    %r8, %rcx
    jge     .Lk_done
    leaq    (%r11,%rcx), %rax
    leaq    (%rsi,%rax,8), %rax     # &A[i*n+k]
    movsd   (%rax), %xmm2
    leaq    (%r9,%rcx), %rax
    leaq    (%rsi,%rax,8), %rax     # &A[j*n+k]
    movsd   (%rax), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk_loop
.Lk_done:
    divsd   %xmm0, %xmm1            # s / d
    movsd   %xmm1, (%rdx)           # A[i*n+j] = s/d

    incq    %r10
    addq    %rdi, %r11
    jmp     .Li_loop

.Lnextj:
    incq    %r8
    addq    %rdi, %r9
    jmp     .Louter

.Lfail:
    leaq    1(%r8), %rax
    ret

.Lret0:
    xorq    %rax, %rax
    ret

    .size cholesky, .-cholesky
