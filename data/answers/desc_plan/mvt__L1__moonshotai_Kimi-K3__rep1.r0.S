    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# System V AMD64:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Single fused row-major pass over A (each element of A is read once):
#   per row i:  x1[i] += A[i][:] . y_1[:]        (dot product, AVX + scalar tail)
#               x2[:]  += A[i][:] * y_2[i]       (rank-1 update, broadcast y_2[i])
# No FMA, no AVX-512. AVX-only 256-bit ops (vbroadcastsd m64->ymm is AVX).
mvt:
    pushq   %rbx                        # save callee-saved rbx
    movq    %r9, %r10                   # r10 = Aptr = &A[i][0] (current row)
    movq    %rdi, %r11
    shlq    $3, %r11                    # r11 = SB = 8*n = row stride/length in bytes
    movq    %r11, %rax
    andq    $-32, %rax                  # rax = SB & ~31 = end offset of 4-wide part
    xorl    %ebx, %ebx                  # rbx = i = 0

.Lrow:
    cmpq    %rdi, %rbx                  # while (i < n)
    jge     .Ldone

    vbroadcastsd (%r8,%rbx,8), %ymm0    # ymm0 = y_2[i] in all four lanes
    vxorpd  %ymm1, %ymm1, %ymm1         # ymm1 = dot-product accumulator = 0
    xorl    %r9d, %r9d                  # r9 = j = column offset in bytes

.Lvec:
    cmpq    %rax, %r9                   # while (j < vecend): 4 doubles/iter
    jge     .Lreduce
    vmovupd (%r10,%r9), %ymm2           # ymm2 = A[i][j..j+3]
    vmulpd  (%rcx,%r9), %ymm2, %ymm3    # ymm3 = A[i][j..j+3] * y_1[j..j+3]
    vaddpd  %ymm3, %ymm1, %ymm1         # acc += ...
    vmulpd  %ymm0, %ymm2, %ymm3         # ymm3 = A[i][j..j+3] * y_2[i]
    vaddpd  (%rdx,%r9), %ymm3, %ymm3    #      + x2[j..j+3]
    vmovupd %ymm3, (%rdx,%r9)           # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    addq    $32, %r9
    jmp     .Lvec

.Lreduce:                               # horizontal sum of ymm1 -> xmm1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rsi,%rbx,8), %xmm1, %xmm1 # += old x1[i]

.Ltail:
    cmpq    %r11, %r9                   # scalar tail: n mod 4 iterations
    jge     .Lrowend
    vmovsd  (%r10,%r9), %xmm2           # xmm2 = A[i][j]
    vmulsd  (%rcx,%r9), %xmm2, %xmm3    # xmm3 = A[i][j] * y_1[j]
    vaddsd  %xmm3, %xmm1, %xmm1         # acc += ...
    vmulsd  %xmm0, %xmm2, %xmm3         # xmm3 = A[i][j] * y_2[i]
    vaddsd  (%rdx,%r9), %xmm3, %xmm3    #      + x2[j]
    vmovsd  %xmm3, (%rdx,%r9)           # x2[j] += A[i][j] * y_2[i]
    addq    $8, %r9
    jmp     .Ltail

.Lrowend:
    vmovsd  %xmm1, (%rsi,%rbx,8)        # x1[i] = old x1[i] + row dot product
    addq    %r11, %r10                  # Aptr += SB (next row of A)
    incq    %rbx
    jmp     .Lrow

.Ldone:
    vzeroupper                          # avoid AVX->SSE transition penalties
    popq    %rbx
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
