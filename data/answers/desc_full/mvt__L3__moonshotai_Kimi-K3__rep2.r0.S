    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    test    %rdi, %rdi
    jle     .Ldone
    mov     %rdi, %r11
    and     $-4, %r11                   # n4 = n rounded down to multiple of 4
    xor     %eax, %eax                  # i = 0
    # %r9 points at A[i][0]; advanced by n*8 after each row

.Lrow:
    vbroadcastsd (%r8,%rax,8), %ymm3    # all lanes = y_2[i]
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator for x1 dot product
    xor     %r10d, %r10d                # j = 0

    # main loop: 4 columns at a time
.Lvec:
    cmp     %r11, %r10
    jae     .Ltail_start
    vmovupd (%r9,%r10,8), %ymm1         # a = A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm2        # y_1[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0         # acc += a * y_1[j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2        # x2[j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1         # a * y_2[i]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10,8)        # x2[j..j+3] += a * y_2[i]
    add     $4, %r10
    jmp     .Lvec

    # scalar tail: remaining n % 4 columns
.Ltail_start:
    vxorpd  %xmm4, %xmm4, %xmm4         # scalar accumulator for dot product
.Ltail:
    cmp     %rdi, %r10
    jae     .Lrow_end
    vmovsd  (%r9,%r10,8), %xmm1         # a = A[i][j]
    vmovsd  (%rcx,%r10,8), %xmm2        # y_1[j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4         # sacc += a * y_1[j]
    vmovsd  (%rdx,%r10,8), %xmm2        # x2[j]
    vmulsd  %xmm3, %xmm1, %xmm1         # a * y_2[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10,8)        # x2[j] += a * y_2[i]
    inc     %r10
    jmp     .Ltail

.Lrow_end:
    # horizontal sum of ymm0 + scalar tail + x1[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)        # x1[i] += dot(A[i][:], y_1)

    lea     (%r9,%rdi,8), %r9           # advance to A[i+1][0]
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lrow

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
