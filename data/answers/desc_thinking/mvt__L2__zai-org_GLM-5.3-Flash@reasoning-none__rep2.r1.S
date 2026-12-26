# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   x1[i] += sum_j A[i*n+j] * y_1[j]        (x1 = x1 + A   * y_1)
#   x2[j] += sum_i A[i*n+j] * y_2[i]        (x2 = x2 + A^T * y_2)
#
# Row i of A is processed as:
#   - dot part : x1[i] += dot(A[i,:], y_1)
#   - axpy part: x2[:]  += y_2[i] * A[i,:]
#
# System V AMD64 arguments:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# No stack traffic and no callee-saved registers are used; all state
# stays in caller-saved registers:
#   rdi : remaining rows
#   rsi : &x1[i]         (walks by 8)
#   rdx : x2 base
#   rcx : y_1 base
#   r8  : &y_2[i]        (walks by 8)
#   r9  : &A[i*n]        (walks by 8*n)
#   r10 : 8*n  (byte length of one row and of x2/y_1)
#   rax : byte offset inside the current row
#   r11 : scratch for the bound checks
#   ymm0/ymm1 : dot accumulators, ymm4 : y_2[i] broadcast
#   ymm2/ymm3/ymm5/ymm6 : scratch
#
# Every vector block is entered only when its end offset still fits
# within 8*n (unsigned compare), so all loads/stores stay inside the
# arrays for any runtime n.  Remaining 0..3 elements are done in scalar
# tail loops.

    .text
    .p2align 4
    .globl mvt
    .type  mvt, @function
mvt:
    mov    %rdi, %r10
    shl    $3,   %r10                  # r10 = 8*n

.Lrow_loop:
    vbroadcastsd (%r8), %ymm4        # ymm4 = y_2[i] in all four lanes

    # ------------- x1[i] += dot( A[i,:], y_1 ) -------------
    vxorps %ymm0, %ymm0, %ymm0
    vxorps %ymm1, %ymm1, %ymm1
    xor    %eax, %eax
.Ldot16:                             # 16 doubles/iter while rax+128 <= 8*n
    lea    128(%rax), %r11
    cmp    %r10, %r11
    ja     .Ldot4
    vmovupd   (%r9,%rax),    %ymm2
    vmulpd    (%rcx,%rax),   %ymm2, %ymm2
    vaddpd    %ymm2, %ymm0,  %ymm0
    vmovupd  32(%r9,%rax),   %ymm2
    vmulpd   32(%rcx,%rax),  %ymm2, %ymm2
    vaddpd    %ymm2, %ymm1,  %ymm1
    vmovupd  64(%r9,%rax),   %ymm2
    vmulpd   64(%rcx,%rax),  %ymm2, %ymm2
    vaddpd    %ymm2, %ymm0,  %ymm0
    vmovupd  96(%r9,%rax),   %ymm2
    vmulpd   96(%rcx,%rax),  %ymm2, %ymm2
    vaddpd    %ymm2, %ymm1,  %ymm1
    add    $128, %rax
    jmp    .Ldot16

.Ldot4:                              # 4 doubles/iter while rax+32 <= 8*n
    lea    32(%rax), %r11
    cmp    %r10, %r11
    ja     .Ldot_red
    vmovupd (%r9,%rax),    %ymm2
    vmulpd  (%rcx,%rax),   %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0,  %ymm0
    add    $32, %rax
    jmp    .Ldot4

.Ldot_red:                           # horizontal sum of ymm1+ymm0 -> scalar
    vaddpd    %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd    %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd    %xmm2, %xmm0, %xmm0

.Ldot_s:                             # remaining 0..3 doubles, scalar
    cmp    %r10, %rax
    jae    .Lx1
.Ldot_t:
    vmovsd (%r9,%rax),  %xmm2
    vmulsd (%rcx,%rax), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add    $8, %rax
    cmp    %r10, %rax
    jb     .Ldot_t

.Lx1:                                # x1[i] += dot product
    vmovsd (%rsi),      %xmm3
    vaddsd %xmm0,       %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add    $8, %rsi

    # ------------- x2[:] += y_2[i] * A[i,:] -------------
    xor    %eax, %eax
.Lax16:                              # 16 doubles/iter while rax+128 <= 8*n
    lea    128(%rax), %r11
    cmp    %r10, %r11
    ja     .Lax4
    vmulpd    (%r9,%rax),    %ymm4, %ymm5
    vaddpd    (%rdx,%rax),   %ymm5, %ymm5
    vmovupd   %ymm5, (%rdx,%rax)
    vmulpd   32(%r9,%rax),   %ymm4, %ymm6
    vaddpd   32(%rdx,%rax),  %ymm6, %ymm6
    vmovupd   %ymm6, 32(%rdx,%rax)
    vmulpd   64(%r9,%rax),   %ymm4, %ymm5
    vaddpd   64(%rdx,%rax),  %ymm5, %ymm5
    vmovupd   %ymm5, 64(%rdx,%rax)
    vmulpd   96(%r9,%rax),   %ymm4, %ymm6
    vaddpd   96(%rdx,%rax),  %ymm6, %ymm6
    vmovupd   %ymm6, 96(%rdx,%rax)
    add    $128, %rax
    jmp    .Lax16

.Lax4:                               # 4 doubles/iter while rax+32 <= 8*n
    lea    32(%rax), %r11
    cmp    %r10, %r11
    ja     .Lax_s
    vmulpd  (%r9,%rax),    %ymm4, %ymm5
    vaddpd  (%rdx,%rax),   %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rax)
    add    $32, %rax
    jmp    .Lax4

.Lax_s:                              # remaining 0..3 doubles, scalar
    cmp    %r10, %rax
    jae    .Lrow_next
.Lax_t:
    vmulsd (%r9,%rax),  %xmm4, %xmm5
    vaddsd (%rdx,%rax), %xmm5, %xmm5
    vmovsd %xmm5, (%rdx,%rax)
    add    $8, %rax
    cmp    %r10, %rax
    jb     .Lax_t

.Lrow_next:
    add    %r10, %r9                 # next row of A
    add    $8,   %r8                 # next y_2 element
    dec    %rdi                      # rows--
    jnz    .Lrow_loop

    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
