# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]      (row-wise dot products)
#   x2[i] += sum_j A[j*n + i] * y_2[j]      (column sums, done as axpy over rows)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit double precision). No AVX-512, no calls.
#
# IMPORTANT: VEX.128 instructions zero the upper 128 bits of the YMM
# destination, so the scalar tail must NOT accumulate into xmm0 (the low
# half of the vector accumulator) before the high half (lanes 2,3) has
# been extracted.  The tail therefore accumulates into xmm1 instead.

    .text
    .globl  mvt
    .type   mvt, @function

# Register usage (System V):
#   rdi = n (kept)
#   rsi = x1 (advances, part 1)
#   rdx = x2 (kept for part 2)
#   rcx = y_1 (kept, part 1)
#   r8  = y_2 (kept for part 2)
#   r9  = A (kept)
#   r10 = outer loop counter
#   r11 = moving row pointer into A
#   rax = inner loop counter
#   rbx = vector-loop limit (callee-saved, pushed)
#   ymm0 = vector dot-product accumulator, xmm1 = scalar tail sum (part 1)
#   ymm4 = broadcasted y_2[j] (part 2)

mvt:
    push    %rbx

# ---------------- Part 1: x1[i] += dot(row i of A, y_1) ----------------
    mov     %r9, %r11               # r11 = current row pointer (starts at A)
    xorl    %r10d, %r10d            # i = 0
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar tail accumulator = 0
    xorl    %eax, %eax              # j = 0
    leaq    -3(%rdi), %rbx          # limit = n - 3 (vector loop while j < limit)

.Lvec1:
    cmp     %rbx, %rax              # j < n-3 ?
    jge     .Ltail1
    vmovupd (%r11,%rax,8), %ymm2    # 4 doubles of row i
    vmovupd (%rcx,%rax,8), %ymm3    # 4 doubles of y_1
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # acc += row*y_1
    addq    $4, %rax
    jmp     .Lvec1

.Ltail1:                            # scalar remainder: j .. n-1
    cmp     %rdi, %rax
    jge     .Lendrow
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     # accumulate into xmm1, NOT into ymm0!
    incq    %rax
    jmp     .Ltail1

.Lendrow:
    # horizontal sum of ymm0 (a0..a3) plus the scalar tail in xmm1.
    # Extract the high lanes FIRST (upper half of ymm0 is still intact here).
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [a2, a3]
    vaddpd  %xmm2, %xmm0, %xmm0     # low lane = a0+a2, high lane = a1+a3
    vaddsd  %xmm1, %xmm0, %xmm0     # a0(+a2) + tail  (zeroing high half OK now)
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = total sum
    vaddsd  (%rsi), %xmm0, %xmm0    # x1[i] + total
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rsi                # advance x1 pointer
    mov     %rdi, %rbx              # advance row pointer by n*8 bytes
    shlq    $3, %rbx
    addq    %rbx, %r11
    incq    %r10
    cmp     %rdi, %r10
    jl      .Lrow_loop

# ---------------- Part 2: x2[i] += sum_j A[j][i] * y_2[j] ----------------
# Done as: for each j: x2[0..n-1] += y_2[j] * row j of A  (axpy)
    mov     %r9, %r11               # r11 = current row pointer (starts at A)
    xorl    %r10d, %r10d            # j = 0
.L2row:
    vbroadcastsd (%r8,%r10,8), %ymm4   # ymm4 = y_2[j] in all lanes
    xorl    %eax, %eax              # i = 0
    leaq    -3(%rdi), %rbx          # limit = n - 3

.L2vec:
    cmp     %rbx, %rax
    jge     .L2tail
    vmovupd (%r11,%rax,8), %ymm2    # 4 doubles of row j
    vmulpd  %ymm4, %ymm2, %ymm2     # * y_2[j]
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%rdx,%rax,8)    # x2[i..i+3] += result
    addq    $4, %rax
    jmp     .L2vec

.L2tail:                            # scalar remainder: i .. n-1
    cmp     %rdi, %rax
    jge     .L2endrow
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2     # zeroes upper ymm4; lane 0 keeps y_2[j] (fine)
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .L2tail

.L2endrow:
    mov     %rdi, %rbx              # advance row pointer by n*8 bytes
    shlq    $3, %rbx
    addq    %rbx, %r11
    incq    %r10
    cmp     %rdi, %r10
    jl      .L2row

    vzeroupper
    pop     %rbx
    ret

    .size   mvt, .-mvt
