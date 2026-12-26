# trmv - y = L * x, where L is an n x n lower-triangular double matrix
# (row-major, only j <= i valid), x is the source vector, y the output.
#
# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
#
# Uses AVX (256-bit) for the per-row dot product; scalar double ops
# for the 1..3 element tail of each row.  Row i of L (elements j = 0..i)
# forms a dot product with x[0..i]; the result goes to y[i].

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    push    %rbx                    # callee-saved: row index i
    push    %r13                    # callee-saved: n

    mov     %rdi, %r13              # r13 = n
    xor     %rbx, %rbx              # rbx = i = 0
    # rcx = y write pointer, advanced by 8 per row
    # rsi = L base, rdx = x base (unchanged throughout)

.Lrow:
    lea     1(%rbx), %r10           # r10 = m = i + 1 (elements in this row)

    # row base: r11 = L + i * n * 8
    mov     %rbx, %rax
    imul    %r13, %rax              # rax = i * n
    lea     (%rsi,%rax,8), %r11     # r11 = L + (i*n)*8  (byte offset 8*i*n)

    mov     %r11, %r8               # r8 = running pointer into current L row
    mov     %rdx, %r9               # r9 = running pointer into x

    vxorpd  %ymm0, %ymm0, %ymm0     # zero accumulator (vector part)

    # ---- vector main loop: floor(m / 4) iterations, 4 doubles each ----
    mov     %r10, %rax
    shr     $2, %rax                # k = m >> 2
    test    %rax, %rax
    jz      .Ltail                  # rows of length 1..3 skip vector loop

.Lvec:
    vmovupd (%r8), %ymm1           # L[i*n + j .. j+3]
    vmulpd  (%r9), %ymm1, %ymm2    # product with x[j .. j+3]
    vaddpd  %ymm2, %ymm0, %ymm0    # accumulate
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lvec

    # ---- scalar tail: (m & 3) elements, includes the diagonal when ----
    # ---- m is not a multiple of 4                                   ----
.Ltail:
    mov     %r10, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .Lstore

.Ltailloop:
    vmovsd  (%r8), %xmm1           # L element (scalar)
    vmulsd  (%r9), %xmm1, %xmm1    # * x element
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate into low lane of ymm0
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Ltailloop

    # ---- horizontal reduction: ymm0 = [s0 s1 s2 s3] -> scalar in lane 0 ----
.Lstore:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2 s3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = (s0+s2) + (s1+s3) = dot product
    vmovsd  %xmm0, (%rcx)           # y[i] = result
    add     $8, %rcx

    inc     %rbx
    cmp     %r13, %rbx
    jne     .Lrow

    pop     %r13
    pop     %rbx
    vzeroupper
    ret

    .size   trmv, .-trmv

    # Supporting only SSE2/AVX/AVX2 here; no AVX-512, no external calls.
    # All accesses are unaligned loads/stores (vmovupd / vmovsd), which
    # AVX permits on any alignment.
