# bicg:  s = A^T * r ;  q = A * p
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
#                 8(%rsp) = r (7th argument on the stack)
#
# Register map inside the body:
#   rbx = m*8            (row stride in bytes = byte length of s and p)
#   r13 = (m*8) & -32    (vector byte bound: chunks of 4 doubles below it)
#   r12 = current row pointer &A[i,0]   (advanced by rbx each row)
#   r11 = i              (row index)
#   rax = j*8            (shared inner byte offset for A row / s / p)
#   ymm0 = vector accumulator for q[i]
#   ymm1 = r[i] broadcast to all 4 lanes
#   xmm6 = scalar-tail accumulator for q[i]   (NOTE: a VEX vaddsd into xmm0
#          would zero bits 255:128 of ymm0 and destroy lanes 2-3 of the
#          vector accumulator, so the tail must NOT accumulate into xmm0;
#          xmm6 is used instead and folded in once per row, after the
#          horizontal reduction)
#   ymm2/ymm3/ymm4/ymm5 = A chunk / s chunk / A*r[i] temp / p chunk,times A
#   xmm7 = reduction temp

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    mov     8(%rsp), %r10           # r10 = r (must load before any push)

    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %rbx
    shl     $3, %rbx                # rbx = m*8
    mov     %rbx, %r13
    and     $-32, %r13              # r13 = (m*8) & -32

    # ---------------- zero s (output-only, initial contents undefined) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.Lzero_vec_test:
    cmp     %r13, %rax
    jge     .Lzero_sca_test
    vmovupd %ymm0, (%rcx,%rax)
    add     $32, %rax
    jmp     .Lzero_vec_test
.Lzero_sca_test:
    cmp     %rbx, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax)
    add     $8, %rax
    jmp     .Lzero_sca_test
.Lzero_done:

    # ---------------- fused pass over the rows of A -----------------------
    xor     %r11d, %r11d            # i = 0
    mov     %rdx, %r12              # r12 = &A[0,0]
.Lrow_test:
    cmp     %rsi, %r11
    jge     .Ldone

    vbroadcastsd (%r10,%r11,8), %ymm1   # ymm1 = { r[i], r[i], r[i], r[i] }
    vxorpd  %ymm0, %ymm0, %ymm0     # reset q[i] vector accumulator
    vxorpd  %xmm6, %xmm6, %xmm6     # reset q[i] scalar-tail accumulator
    xor     %eax, %eax              # j byte offset = 0

    # --- vector part: 4 doubles per iteration, floor(m/4) iterations ------
.Lvec_test:
    cmp     %r13, %rax
    jge     .Ltail_test
    vmovupd (%r12,%rax), %ymm2      # A[i, j .. j+3]
    vmovupd (%rcx,%rax), %ymm3      # s[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm4     # A * r[i]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)      # s[j..j+3] += A[i,j..j+3] * r[i]
    vmovupd (%r9,%rax), %ymm5       # p[j .. j+3]
    vmulpd  %ymm2, %ymm5, %ymm5     # A * p
    vaddpd  %ymm5, %ymm0, %ymm0     # q[i] partial sums (4 lanes)
    add     $32, %rax
    jmp     .Lvec_test

    # --- scalar tail: m mod 4 iterations ----------------------------------
.Ltail_test:
    cmp     %rbx, %rax
    jge     .Lreduce
    vmovsd  (%r12,%rax), %xmm2      # A[i,j]
    vmovsd  (%rcx,%rax), %xmm3      # s[j]
    vmulsd  %xmm2, %xmm1, %xmm4     # A[i,j] * r[i]   (low lane of xmm1)
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax)      # s[j] += A[i,j] * r[i]
    vmovsd  (%r9,%rax), %xmm5       # p[j]
    vmulsd  %xmm2, %xmm5, %xmm5     # A[i,j] * p[j]
    vaddsd  %xmm5, %xmm6, %xmm6     # into dedicated scalar accumulator
    add     $8, %rax
    jmp     .Ltail_test

    # --- horizontal reduction of q[i], store once per row -----------------
.Lreduce:
    vextractf128 $1, %ymm0, %xmm7   # xmm7 = lanes 2,3
    vaddpd  %xmm7, %xmm0, %xmm0     # xmm0 = lanes (0+2), (1+3)
    vunpckhpd %xmm0, %xmm0, %xmm7   # xmm7 = lane (1+3) duplicated
    vaddsd  %xmm7, %xmm0, %xmm0     # low lane = sum of all 4 lanes
    vaddsd  %xmm6, %xmm0, %xmm0     # + scalar-tail contributions
    vmovsd  %xmm0, (%r8,%r11,8)     # q[i] = dot(A[i,:], p)

    add     %rbx, %r12              # next row of A
    inc     %r11
    jmp     .Lrow_test

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
