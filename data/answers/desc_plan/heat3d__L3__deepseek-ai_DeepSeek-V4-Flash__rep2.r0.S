    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # Compute constants
    movq    %rsi, %r12          # r12 = n
    subq    $2, %r12            # r12 = n-2 (interior upper bound)
    movq    %r12, %r13          # r13 = n-2 (also used as loop bound)
    imulq   $8, %rsi, %r14      # r14 = n*8 (bytes per j row)
    imulq   %rsi, %rsi          # rsi = n*n
    imulq   $8, %rsi, %r15      # r15 = n*n*8 (bytes per i plane)

    # r8 = tstep counter
    xorl    %r8d, %r8d
    cmpq    %rdi, %r8
    jge     .Ldone

.Ltstep_loop:
    # Pass A -> B (source in rdx, dest in rcx)
    # Outer i loop: i from 1 to r12 (n-2)
    movq    $1, %r9             # i = 1
    cmpq    %r12, %r9
    jg      .Lpass2_start       # if i > n-2, skip pass1 inner loops

.Li_loop_AtoB:
    # For fixed i, compute base offset = i * n*n*8
    movq    %r9, %rax
    imulq   %r15, %rax          # rax = i * n*n*8
    addq    %rdx, %rax          # rax = A + offset

    # Middle j loop: j from 1 to r12
    movq    $1, %r10
    cmpq    %r12, %r10
    jg      .Lnext_i_AtoB

.Lj_loop_AtoB:
    # For fixed i,j, compute base = A + (i*n*n + j*n)*8
    # Already have rax pointing to i-plane start; add j*n*8
    movq    %r10, %r11
    imulq   %r14, %r11          # r11 = j * n*8
    leaq    (%rax,%r11), %rbx   # rbx = A + i*n*n*8 + j*n*8
    # rbx = current row start in A

    # Need also B row base: B + same offset
    movq    %r9, %r11
    imulq   %r15, %r11          # i*n*n*8
    movq    %r11, %rsi          # save i offset
    movq    %r10, %r11
    imulq   %r14, %r11          # j*n*8
    addq    %r11, %rsi          # total offset
    leaq    (%rcx,%rsi), %rdi   # rdi = B + offset

    # Innermost k loop: k = 1 to r12
    movq    $1, %r11
    cmpq    %r12, %r11
    jg      .Lnext_j_AtoB

    # Vectorized k loop: process 4 doubles at a time
    # For k=1, we need A[k-1], A[k], A[k+1] – so we can start at k=1
    # Vector loop: while k+3 <= r12 (i.e., k <= r12-3)
    movq    %r12, %rax
    subq    $3, %rax            # rax = r12-3 (last k that can start a vector)
    cmpq    %rax, %r11
    jg      .Lk_tail_AtoB

.Lk_vector_AtoB:
    # Load 4 consecutive doubles from A: at offsets (k-1), (k), (k+1)
    # Row base in rbx (A), row base in rdi (B)
    # Calculate pointers:
    leaq    -8(%rbx,%r11,8), %rsi   # rsi = A + (k-1)*8
    vmovupd (%rsi), %ymm0           # ymm0 = A[k-1..k+2] (left)
    vmovupd 8(%rsi), %ymm1          # ymm1 = A[k..k+3] (center)
    vmovupd 16(%rsi), %ymm2         # ymm2 = A[k+1..k+4] (right)

    # k-axis second diff: A[k-1] - 2*A[k] + A[k+1]
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm3 = A[k-1]+A[k+1]
    vsubpd  %ymm1, %ymm1, %ymm4    # ymm4 = 0 - 2*A[k]? do multiply later
    vmulpd  .Ltwo(%rip), %ymm1, %ymm4   # ymm4 = -2*A[k]
    vaddpd  %ymm3, %ymm4, %ymm5    # ymm5 = k_diff

    # j-axis: need A[i][j-1][k], A[i][j][k], A[i][j+1][k]
    # j-1 row: row_base - n*8
    leaq    -8(%rbx,%r11,8), %rsi  # rsi = A + (k-1)*8 for row j-1
    subq    %r14, %rsi              # rsi = row j-1 start + (k-1)*8
    vmovupd (%rsi), %ymm0           # ymm0 = A[j-1][k-1..k+2]
    vmovupd 8(%rsi), %ymm1          # ymm1 = A[j-1][k..k+3] (center)
    # row j+1:
    leaq    (%rbx,%r11,8), %rsi     # rsi = A + (k)*8 for row j
    addq    %r14, %rsi              # rsi = row j+1 start + (k)*8? careful
    # Actually we need correct offsets for k. Let's recompute cleanly.

    # For j-axis, we need A[j-1][k], A[j][k], A[j+1][k]
    # Load k-th elements from three rows (scalar or vector per k)
    # Because j-dimension is not contiguous, we load one vector per k-position.
    # We'll do this by loading three vectors with stride n*8 between them.
    # For a vector of 4 k values, we need:
    #   A[j-1][k..k+3], A[j][k..k+3], A[j+1][k..k+3]
    # We already have center (ymm1) from above (A[j][k..k+3]).
    # Load j-1:
    movq    %rbx, %rsi
    subq    %r14, %rsi              # rsi = A + (j-1)*n*8 + i*plane
    leaq    (%rsi,%r11,8), %rsi     # rsi = A + i*plane + (j-1)*n*8 + k*8
    vmovupd (%rsi), %ymm6           # ymm6 = A[j-1][k..k+3]
    # Load j+1:
    movq    %rbx, %rsi
    addq    %r14, %rsi              # rsi = A + (j+1)*n*8 + i*plane
    leaq    (%rsi,%r11,8), %rsi     # rsi = A + i*plane + (j+1)*n*8 + k*8
    vmovupd (%rsi), %ymm7           # ymm7 = A[j+1][k..k+3]
    # j-diff = A[j-1] - 2*A[j] + A[j+1]
    vaddpd  %ymm6, %ymm7, %ymm2    # ymm2 = A[j-1]+A[j+1]
    vmulpd  .Ltwo(%rip), %ymm1, %ymm0   # ymm0 = -2*A[j]
    vaddpd  %ymm2, %ymm0, %ymm3    # ymm3 = j_diff

    # i-axis: need A[i-1][j][k], A[i][j][k], A[i+1][j][k]
    # A[i-1] is plane_below = A - i_plane_bytes
    # We already have center (ymm1) which is A[i][j][k..k+3]
    # Load i-1:
    movq    %rbx, %rsi
    subq    %r15, %rsi              # rsi = A + (i-1)*plane
    addq    %r11, %rsi              # rsi += k (but need *8)
    imulq   $8, %r11, %rax
    addq    %rax, %rsi              # rsi = A + (i-1)*plane + (j*n + k)*8
    vmovupd (%rsi), %ymm6           # ymm6 = A[i-1][j][k..k+3]
    # Load i+1:
    movq    %rbx, %rsi
    addq    %r15, %rsi              # rsi = A + (i+1)*plane
    addq    %r11, %rsi
    imulq   $8, %r11, %rax
    addq    %rax, %rsi              # rsi = A + (i+1)*plane + (j*n + k)*8
    vmovupd (%rsi), %ymm7           # ymm7 = A[i+1][j][k..k+3]
    # i-diff = A[i-1] - 2*A[i] + A[i+1]
    vaddpd  %ymm6, %ymm7, %ymm2    # ymm2 = A[i-1]+A[i+1]
    vmulpd  .Ltwo(%rip), %ymm1, %ymm0   # ymm0 = -2*A[i]
    vaddpd  %ymm2, %ymm0, %ymm4    # ymm4 = i_diff

    # Sum all three diffs and multiply by 0.125
    vaddpd  %ymm5, %ymm3, %ymm0    # ymm0 = k_diff + j_diff
    vaddpd  %ymm0, %ymm4, %ymm0    # ymm0 = total diff
    vmulpd  .Leighth(%rip), %ymm0, %ymm0  # ymm0 = diff * 0.125
    # Add original A and store to B
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 = A + result
    # Store to B at same offsets (k..k+3)
    leaq    (%rdi,%r11,8), %rsi    # rsi = B + k*8
    vmovupd %ymm0, (%rsi)

    # Advance k by 4
    addq    $4, %r11
    cmpq    %rax, %r11             # compare k with r12-3
    jle     .Lk_vector_AtoB

.Lk_tail_AtoB:
    # Scalar tail for remaining k (1-3 elements)
    cmpq    %r12, %r11
    jg      .Lnext_j_AtoB

.Lk_scalar_AtoB:
    # Compute element (i,j,k) for scalar k
    # A index = (i*n + j)*n + k
    movq    %r11, %rax
    imulq   %r14, %r10, %rcx       # rcx = j*n*8
    # Actually better compute pointer directly
    leaq    (%rbx,%r11,8), %rsi    # rsi = A + i*plane + j*n*8 + k*8
    movsd   (%rsi), %xmm0          # xmm0 = A[k]
    # k-1, k+1 (if k==1 or k==n-2 they are boundary but valid)
    movsd   -8(%rsi), %xmm1        # A[k-1]
    movsd   8(%rsi), %xmm2         # A[k+1]
    addsd   %xmm1, %xmm2
    mulsd   .Ltwo(%rip), %xmm0     # 2*A[k]
    subsd   %xmm0, %xmm2           # A[k-1] - 2*A[k] + A[k+1] (k_diff)

    # j-1, j, j+1
    movq    %rbx, %rax
    subq    %r14, %rax
    leaq    (%rax,%r11,8), %rax    # A + (j-1)*n*8 + k*8
    movsd   (%rax), %xmm3          # A[j-1]
    movq    %rbx, %rax
    addq    %r14, %rax
    leaq    (%rax,%r11,8), %rax    # A + (j+1)*n*8 + k*8
    movsd   (%rax), %xmm4          # A[j+1]
    addsd   %xmm3, %xmm4
    movsd   (%rsi), %xmm3          # A[j] (center)
    mulsd   .Ltwo(%rip), %xmm3
    subsd   %xmm3, %xmm4           # j_diff

    # i-1, i, i+1
    movq    %rbx, %rax
    subq    %r15, %rax
    leaq    (%rax,%r11,8), %rax    # A + (i-1)*plane + k*8
    movsd   (%rax), %xmm5          # A[i-1]
    movq    %rbx, %rax
    addq    %r15, %rax
    leaq    (%rax,%r11,8), %rax    # A + (i+1)*plane + k*8
    movsd   (%rax), %xmm6          # A[i+1]
    addsd   %xmm5, %xmm6
    movsd   (%rsi), %xmm5          # A[i] (center)
    mulsd   .Ltwo(%rip), %xmm5
    subsd   %xmm5, %xmm6           # i_diff

    # sum and scale
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    mulsd   .Leighth(%rip), %xmm6  # *0.125
    movsd   (%rsi), %xmm0          # reload A[k]
    addsd   %xmm0, %xmm6
    # store to B
    leaq    (%rdi,%r11,8), %rax
    movsd   %xmm6, (%rax)

    incq    %r11
    cmpq    %r12, %r11
    jle     .Lk_scalar_AtoB

.Lnext_j_AtoB:
    incq    %r10
    cmpq    %r12, %r10
    jle     .Lj_loop_AtoB

.Lnext_i_AtoB:
    incq    %r9
    cmpq    %r12, %r9
    jle     .Li_loop_AtoB

.Lpass2_start:
    # Pass B -> A (source in rcx, dest in rdx)
    # Same structure, just swap A and B pointers.
    movq    $1, %r9
    cmpq    %r12, %r9
    jg      .Lnext_tstep

.Li_loop_BtoA:
    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax          # rax = B + i*plane
    movq    $1, %r10
    cmpq    %r12, %r10
    jg      .Lnext_i_BtoA

.Lj_loop_BtoA:
    movq    %r10, %r11
    imulq   %r14, %r11
    leaq    (%rax,%r11), %rbx   # rbx = B + i*plane + j*n*8
    # A base for destination:
    movq    %r9, %r11
    imulq   %r15, %r11
    movq    %r11, %rsi
    movq    %r10, %r11
    imulq   %r14, %r11
    addq    %r11, %rsi
    leaq    (%rdx,%rsi), %rdi   # rdi = A + i*plane + j*n*8

    movq    $1, %r11
    cmpq    %r12, %r11
    jg      .Lnext_j_BtoA

    # vector and scalar tail – identical code to AtoB but with B as source, A as dest
    # We'll reuse the same logic, just swap roles.
    movq    %r12, %rax
    subq    $3, %rax
    cmpq    %rax, %r11
    jg      .Ltail_BtoA

.Lvec_BtoA:
    # similar to AtoB, but read from B (rbx) and write to A (rdi)
    leaq    -8(%rbx,%r11,8), %rsi
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd 16(%rsi), %ymm2
    vaddpd  %ymm0, %ymm2, %ymm3
    vmulpd  .Ltwo(%rip), %ymm1, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm5

    movq    %rbx, %rsi
    subq    %r14, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm6
    movq    %rbx, %rsi
    addq    %r14, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm2
    vmulpd  .Ltwo(%rip), %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm3

    movq    %rbx, %rsi
    subq    %r15, %rsi
    addq    %r11, %rsi
    imulq   $8, %r11, %rax
    addq    %rax, %rsi
    vmovupd (%rsi), %ymm6
    movq    %rbx, %rsi
    addq    %r15, %rsi
    addq    %r11, %rsi
    imulq   $8, %r11, %rax
    addq    %rax, %rsi
    vmovupd (%rsi), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm2
    vmulpd  .Ltwo(%rip), %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm4

    vaddpd  %ymm5, %ymm3, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm0
    vmulpd  .Leighth(%rip), %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    leaq    (%rdi,%r11,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %r11
    cmpq    %rax, %r11   # compare with r12-3 computed earlier? careful rax overwritten
    # we need preserve limit, use another reg? let's use r13 for this
    # but r13 is n-2, we have saved limit in r12? Actually r12 = n-2
    # we computed limit = r12-3, but rax is clobbered. Let's reload.
    movq    %r12, %rax
    subq    $3, %rax
    cmpq    %rax, %r11
    jle     .Lvec_BtoA

.Ltail_BtoA:
    cmpq    %r12, %r11
    jg      .Lnext_j_BtoA
.Lscalar_BtoA:
    # scalar same as AtoB but with source B and dest A
    leaq    (%rbx,%r11,8), %rsi
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    addsd   %xmm1, %xmm2
    mulsd   .Ltwo(%rip), %xmm0
    subsd   %xmm0, %xmm2

    movq    %rbx, %rax
    subq    %r14, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm3
    movq    %rbx, %rax
    addq    %r14, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   (%rsi), %xmm3
    mulsd   .Ltwo(%rip), %xmm3
    subsd   %xmm3, %xmm4

    movq    %rbx, %rax
    subq    %r15, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm5
    movq    %rbx, %rax
    addq    %r15, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm6
    addsd   %xmm5, %xmm6
    movsd   (%rsi), %xmm5
    mulsd   .Ltwo(%rip), %xmm5
    subsd   %xmm5, %xmm6

    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    mulsd   .Leighth(%rip), %xmm6
    movsd   (%rsi), %xmm0
    addsd   %xmm0, %xmm6
    leaq    (%rdi,%r11,8), %rax
    movsd   %xmm6, (%rax)

    incq    %r11
    cmpq    %r12, %r11
    jle     .Lscalar_BtoA

.Lnext_j_BtoA:
    incq    %r10
    cmpq    %r12, %r10
    jle     .Lj_loop_BtoA

.Lnext_i_BtoA:
    incq    %r9
    cmpq    %r12, %r9
    jle     .Li_loop_BtoA

.Lnext_tstep:
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Ltstep_loop

.Ldone:
    # Restore callee-saved
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 8
.Ltwo:
    .double 2.0
.Leighth:
    .double 0.125
.size heat3d, .-heat3d
