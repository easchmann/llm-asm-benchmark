# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:  s[j] = sum_i A[i*m + j] * r[i]      (A^T * r)
#            q[i] = sum_j A[i*m + j] * p[j]      (A   * p)
#
# GNU assembler, AT&T syntax, x86-64 System V.  AVX2 + FMA3 only (no AVX-512).
# One pass over A; s is zeroed first since it is write-only.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    # Save callee-saved registers used below.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Argument setup:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
    #   7th arg (r) at 8(%rsp) on entry -> 48(%rsp) after 5 pushes.
    mov    %rdx, %r12              # r12 = A (current row base)
    mov    %rcx, %r13              # r13 = s base
    mov    %r8,  %r14              # r14 = q (current output pointer)
    mov    %r9,  %r15              # r15 = p base
    mov    48(%rsp), %rbx          # rbx = r (walker, +8 per row)
    lea    0(,%rdi,8), %r11        # r11 = m * 8 (bytes per matrix row)

    #------------------------------------------------------------------
    # Phase 1: zero s (s contents are undefined on entry).
    #------------------------------------------------------------------
    mov    %rdi, %rcx
    shr    $2, %rcx                # rcx = m / 4 (full 4-element chunks)
    xor    %r10d, %r10d            # r10 = byte offset in s
    vxorpd %ymm2, %ymm2, %ymm2
    test   %rcx, %rcx
    je     .Lzero_tail
.Lzero_vec:
    vmovupd %ymm2, (%r13,%r10)
    add    $32, %r10
    dec    %rcx
    jnz    .Lzero_vec
.Lzero_tail:
    mov    %rdi, %rcx
    and    $3, %rcx                # rcx = m % 4 leftover elements
    vxorpd %xmm2, %xmm2, %xmm2
    test   %rcx, %rcx
    je     .Lzero_done
.Lzero_scal:
    vmovsd %xmm2, (%r13,%r10)
    add    $8, %r10
    dec    %rcx
    jnz    .Lzero_scal
.Lzero_done:

    #------------------------------------------------------------------
    # Phase 2: main loop over rows i = 0 .. n-1  (rsi counts down from n)
    #------------------------------------------------------------------
.Lrow:
    vbroadcastsd (%rbx), %ymm0     # ymm0 = r[i] in all lanes
    vxorpd %ymm5, %ymm5, %ymm5     # ymm5 = dot-product accumulator for q[i]
    vxorpd %xmm6, %xmm6, %xmm6     # xmm6 = scalar-tail accumulator for q[i]
    xor    %r10d, %r10d            # r10 = byte offset in current row / s / p

    # ---- vector part: 4 elements at a time ----
    mov    %rdi, %rcx
    shr    $2, %rcx                # rcx = m / 4
    test   %rcx, %rcx
    je     .Ltail
.Lvec:
    vmovupd    (%r12,%r10), %ymm1          # ymm1 = A[i*m + j .. j+3]
    vmovupd    (%r13,%r10), %ymm2          # ymm2 = s[j .. j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2        # ymm2 += A * r[i]   (s update)
    vmovupd    %ymm2, (%r13,%r10)
    vmovupd    (%r15,%r10), %ymm3          # ymm3 = p[j .. j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm5        # ymm5 += A * p      (q accumulator)
    add    $32, %r10
    dec    %rcx
    jnz    .Lvec

    #---- scalar tail: m % 4 elements (r10 already at 8*(m - m%4)) ----
.Ltail:
    mov    %rdi, %rcx
    and    $3, %rcx
    test   %rcx, %rcx
    je     .Lrow_end
.Lscal:
    vmovsd     (%r12,%r10), %xmm1          # xmm1 = A element
    vmovsd     (%r13,%r10), %xmm2          # xmm2 = s element
    vfmadd231sd %xmm0, %xmm1, %xmm2        # s[j] += A * r[i]
    vmovsd     %xmm2, (%r13,%r10)
    vmovsd     (%r15,%r10), %xmm3          # xmm3 = p element
    vfmadd231sd %xmm3, %xmm1, %xmm6        # q[i] tail accumulator += A * p
    add    $8, %r10
    dec    %rcx
    jnz    .Lscal

.Lrow_end:
    # Fold the four lanes of ymm5 into lane 0 of xmm1:
    #   after vaddpd: lane0 = a0+a2, lane1 = a1+a3
    #   vhaddpd:      lane0 = (a0+a2) + (a1+a3) = full sum
    vextractf128 $1, %ymm5, %xmm1
    vaddpd     %xmm5, %xmm1, %xmm1
    vhaddpd    %xmm1, %xmm1, %xmm1
    vaddsd     %xmm6, %xmm1, %xmm1         # add scalar-tail contribution
    vmovsd     %xmm1, (%r14)               # q[i] = result
    add    $8, %r14

    add    %r11, %r12              # advance A to next row
    add    $8, %rbx                # advance r to next element
    dec    %rsi
    jnz    .Lrow

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size bicg, .-bicg
