    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   %rdi = n
#   %rsi = L   (advanced row by row)
#   %rdx = x
#   %rcx = y
# Scratch: %rax = vecend, %r8 = i, %r10 = n*8 (row stride), %r11 = j
# Vector accum: %ymm2; temporaries %ymm0/%ymm1, %xmm0/%xmm1

trmv:
    movq    %rdi, %r10
    shlq    $3, %r10                # r10 = n * 8 (byte stride between rows)
    xorl    %r8d, %r8d              # i = 0

.Louter:                            # for each row i (n >= 1, so enter unconditionally)
    leaq    1(%r8), %rax
    andq    $-4, %rax               # rax = (i+1) & -4 : vector-loop bound

    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator = 0
    xorl    %r11d, %r11d            # j = 0

# Vector inner loop: 4 doubles per iteration, j < vecend guarantees
# we stay strictly inside L[i*n .. i*n+i] and x[0 .. i].
.Lvec:
    cmpq    %rax, %r11
    jge     .Lvec_done
    vmovupd (%rsi,%r11,8), %ymm0    # L[i*n+j .. i*n+j+3]
    vmovupd (%rdx,%r11,8), %ymm1    # x[j .. j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $4, %r11
    jmp     .Lvec

.Lvec_done:
    # Horizontally reduce ymm2 to a scalar in the low lane of xmm2.
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2     # 2 partial sums in xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2     # low lane of xmm2 = total so far

# Scalar tail loop: processes the (i+1) mod 4 leftover elements (0..3 iters).
.Ltail:
    cmpq    %r8, %r11
    jg      .Ltail_done             # exit when j > i
    vmovsd  (%rsi,%r11,8), %xmm0    # L[i*n+j]
    vmulsd  (%rdx,%r11,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $1, %r11
    jmp     .Ltail

.Ltail_done:
    vmovsd  %xmm2, (%rcx,%r8,8)     # y[i] = dot product result

    addq    $1, %r8                 # i++
    addq    %r10, %rsi              # advance L to next row
    cmpq    %rdi, %r8
    jl      .Louter                 # while i < n

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
