.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Callee-saved: rbx, r12, r13, r14, r15, rbp
# We also need to be careful with ymm0-7 (caller saved) but that's fine.

atax:
    # Save callee-saved registers
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11

    # Save arguments to callee-saved registers
    mov    %rdi, %r11      # r11 = m (outer loop bound)
    mov    %rsi, %rbx      # rbx = n
    mov    %rdx, %r12      # r12 = A base
    mov    %rcx, %r13      # r13 = x base
    mov    %r8,  %r14      # r14 = y base
    mov    %r9,  %r15      # r15 = tmp base

    # ---------------------------------------------------------
    # Phase 0: Zero out y (n doubles)
    # ---------------------------------------------------------
    mov    %r14, %r9       # r9 = current y pointer
    mov    %rbx, %rdx      # rdx = remaining elements to zero
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0

    # Unroll 4x: store 16 doubles per iteration
    # While n >= 16
    cmp    $16, %rdx
    jl     .Lzero_tail4
.Lzero_loop16:
    vmovupd %ymm0, (%r9)
    vmovupd %ymm0, 32(%r9)
    vmovupd %ymm0, 64(%r9)
    vmovupd %ymm0, 96(%r9)
    add    $128, %r9
    sub    $16, %rdx
    cmp    $16, %rdx
    jge    .Lzero_loop16

.Lzero_tail4:
    # While n >= 4
    cmp    $4, %rdx
    jl     .Lzero_tail_scalar
.Lzero_loop4:
    vmovupd %ymm0, (%r9)
    add    $32, %r9
    sub    $4, %rdx
    cmp    $4, %rdx
    jge    .Lzero_loop4

.Lzero_tail_scalar:
    # While n > 0
    jle    .Lmain_loop_start
.Lzero_scalar:
    movsd  %xmm0, (%r9)
    add    $8, %r9
    dec    %rdx
    jg     .Lzero_scalar

    # ---------------------------------------------------------
    # Main Loop: i from 0 to m-1
    # ---------------------------------------------------------
.Lmain_loop_start:
    mov    $0, %rsi        # i = 0

.Louter_loop:
    # Compute A row start: A + i * n * 8
    mov    %rsi, %rax
    imul   %rbx, %rax
    shl    $3, %rax        # * 8
    lea    (%r12, %rax), %rdx  # rdx = A row start

    # Save row start for Phase 2
    mov    %rdx, %r11      # r11 = A row start (for Phase 2)

    # ---------------------------------------------------------
    # Phase 1: Compute tmp[i] = dot(A_row, x)
    # ---------------------------------------------------------
    mov    %r13, %r8       # r8 = x pointer (current)
    mov    %rbx, %rcx      # rcx = remaining j elements
    mov    %r15, %r9       # r9 = tmp pointer (current i)

    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Unroll 4x: process 16 doubles per super-iteration
    # While n >= 16
    cmp    $16, %rcx
    jl     .Ldot_tail4
.Ldot_loop16:
    # Iteration 1: add to ymm0
    vmovupd (%r11), %ymm4
    vmovupd (%r8),  %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add    $32, %r11
    add    $32, %r8

    # Iteration 2: add to ymm1
    vmovupd (%r11), %ymm4
    vmovupd (%r8),  %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add    $32, %r11
    add    $32, %r8

    # Iteration 3: add to ymm2
    vmovupd (%r11), %ymm4
    vmovupd (%r8),  %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add    $32, %r11
    add    $32, %r8

    # Iteration 4: add to ymm3
    vmovupd (%r11), %ymm4
    vmovupd (%r8),  %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add    $32, %r11
    add    $32, %r8

    sub    $16, %rcx
    cmp    $16, %rcx
    jge    .Ldot_loop16

.Ldot_tail4:
    # While n >= 4: add to ymm0
    cmp    $4, %rcx
    jl     .Ldot_tail_scalar
.Ldot_loop4:
    vmovupd (%r11), %ymm4
    vmovupd (%r8),  %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add    $32, %r11
    add    $32, %r8
    sub    $4, %rcx
    cmp    $4, %rcx
    jge    .Ldot_loop4

.Ldot_tail_scalar:
    # Handle remaining 1-3 elements with scalar ops
    jle    .Ldot_hsum

.Ldot_scalar:
    movsd  (%r11), %xmm4
    movsd  (%r8),  %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    add    $8, %r11
    add    $8, %r8
    dec    %rcx
    jg     .Ldot_scalar

.Ldot_hsum:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3
    # ymm0 += ymm1, ymm2 += ymm3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    # ymm0 += ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    # Now ymm0 has [s0+s2, s1+s3, s0+s2, s1+s3]
    # Extract high 128-bit: xmm4 = ymm0[128:255]
    vextractf128 $1, %ymm0, %xmm4
    # Add low 128-bit: xmm4 += ymm0[0:127]
    vmovdqa %ymm0, %xmm5   # low 128 bits
    vaddpd  %xmm5, %xmm4, %xmm4
    # Now xmm4 has [a+c, b+d]
    # Extract high 64-bit: xmm5 = xmm4[64:127]
    vextractf128 $0, %xmm4, %xmm5
    # We need the high double of the 128-bit value
    # Use shift or extract
    # Actually, vextractf128 gets 128-bit chunks. For 64-bit, we need a different approach.
    # Let's use: move high double to low double, then add.
    # Simpler: use vpermilpd or just scalar add.
    # Let's reload: the sum of all 8 elements is in xmm4 as [sum_lo, sum_hi]
    # where sum_lo = lane0+lane2, sum_hi = lane1+lane3.
    # We need sum_lo + sum_hi.
    # Move sum_hi to xmm5:
    # Use vextractf128 didn't give us 64-bit. Let's do:
    mov    %xmm4, %xmm5
    psrldq $8, %xmm5       # shift left 64 bits -> high double to low position
    vaddsd %xmm5, %xmm4, %xmm4
    # Now xmm4 low 64-bit is the total sum.

    # Store to tmp[i]
    movsd  %xmm4, (%r9)
    add    $8, %r15       # Advance tmp pointer for next i

    # ---------------------------------------------------------
    # Phase 2: y += A_row * tmp[i]
    # ---------------------------------------------------------
    # tmp[i] is in xmm4 (low 64-bit)
    # Broadcast to ymm5
    vbroadcastsd %xmm4, %ymm5

    # Reset A pointer to row start
    mov    %r11, %r8      # r8 = A current pointer
    mov    %r14, %r9      # r9 = y current pointer
    mov    %rbx, %rcx     # rcx = remaining j elements

    # While n >= 4
    cmp    $4, %rcx
    jl     .Ly_update_scalar
.Ly_update_loop:
    vmovupd (%r8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd (%r9), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r9)
    add    $32, %r8
    add    $32, %r9
    sub    $4, %rcx
    cmp    $4, %rcx
    jge    .Ly_update_loop

.Ly_update_scalar:
    # Handle remaining 1-3 elements
    jle    .Lnext_outer

.Ly_update_tail:
    movsd  (%r8), %xmm6
    vmulsd %xmm4, %xmm6, %xmm6
    movsd  (%r9), %xmm7
    vaddsd %xmm6, %xmm7, %xmm7
    movsd  %xmm7, (%r9)
    add    $8, %r8
    add    $8, %r9
    dec    %rcx
    jg     .Ly_update_tail

.Lnext_outer:
    # Next i
    inc    %rsi
    cmp    %r11, %rsi
    jl     .Louter_loop

    # ---------------------------------------------------------
    # Epilogue
    # ---------------------------------------------------------
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size atax, .-atax
