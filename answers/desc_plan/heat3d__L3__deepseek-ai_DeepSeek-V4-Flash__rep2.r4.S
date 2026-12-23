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
    movq    %rsi, %r12          # r12 = n (saved)
    subq    $2, %r12            # r12 = n-2 (interior upper bound)
    movq    %r12, %r15          # r15 = n-2

    imulq   $8, %rsi, %r14      # r14 = n*8 (bytes per j row)
    movq    %rsi, %r13          # r13 = n (temporary for n*n)
    imulq   %rsi, %r13          # r13 = n*n
    imulq   $8, %r13, %r13      # r13 = n*n*8 (bytes per i plane)

    # r8 = tstep counter
    xorl    %r8d, %r8d
    cmpq    %rdi, %r8
    jge     .Ldone

.Ltstep_loop:
    # Pass A -> B (source in rdx, dest in rcx)
    # Outer i loop: i from 1 to n-2
    movq    $1, %r9             # i = 1
    cmpq    %r12, %r9
    jg      .Lpass2_start

.Li_loop_AtoB:
    # For fixed i, compute base offset = i * n*n*8 (r13)
    movq    %r9, %rax
    imulq   %r13, %rax          # rax = i * n*n*8
    addq    %rdx, %rax          # rax = A + i*plane

    # Middle j loop: j from 1 to n-2
    movq    $1, %r10
    cmpq    %r12, %r10
    jg      .Lnext_i_AtoB

.Lj_loop_AtoB:
    # For fixed i,j, compute pointer to row start in A
    movq    %r10, %r11
    imulq   %r14, %r11          # r11 = j * n*8
    leaq    (%rax,%r11), %rbx   # rbx = A + i*plane + j*n*8

    # Compute pointer to row start in B
    movq    %r9, %r11
    imulq   %r13, %r11          # i*plane
    movq    %r10, %rsi
    imulq   %r14, %rsi          # j*n*8
    addq    %rsi, %r11
    leaq    (%rcx,%r11), %rdi   # rdi = B + i*plane + j*n*8

    # Innermost k loop: k = 1 to n-2
    movq    $1, %r11
    cmpq    %r12, %r11
    jg      .Lnext_j_AtoB

    # Vector loop: process k from 1 to n-2 in steps of 4
    # But need to be careful: we need A[k-1], A[k], A[k+1] for each k
    # So for vector of 4 k values, we access A[k0-1..k0+4]
    # This is valid as long as k0+4 <= n-1 (since k0+1 <= n-2 for k0 <= n-5)
    # But n-2 might not be a multiple of 4, so vector limit = n-5 (or n-2-3)
    movq    %r12, %rax
    subq    $3, %rax            # rax = n-5 = last valid k0 for vector loop

.Lk_vector_AtoB:
    cmpq    %rax, %r11
    jg      .Lk_tail_AtoB

    # Load center row for this k-vector from A at position k
    leaq    (%rbx,%r11,8), %rsi
    vmovupd (%rsi), %ymm1           # ymm1 = A[k..k+3] (center)
    vmovupd -8(%rsi), %ymm0         # ymm0 = A[k-1..k+2]
    vmovupd 8(%rsi), %ymm2          # ymm2 = A[k+1..k+4]

    # k-axis second diff: A[k-1] + A[k+1] - 2*A[k]
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm3 = A[k-1]+A[k+1]
    vmovupd .Ltwo_vec(%rip), %ymm4  # ymm4 = [2,2,2,2]
    vmulpd  %ymm4, %ymm1, %ymm5    # ymm5 = 2*A[k]
    vsubpd  %ymm5, %ymm3, %ymm6    # ymm6 = k_diff = A[k-1]+A[k+1] - 2*A[k]

    # j-axis: load j-1 and j+1 rows
    movq    %rbx, %rsi
    subq    %r14, %rsi             # rsi = A + (j-1)*n*8 + i*plane
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm0          # ymm0 = A[j-1][k..k+3]
    
    movq    %rbx, %rsi
    addq    %r14, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm2          # ymm2 = A[j+1][k..k+3]
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm3 = A[j-1]+A[j+1]
    vmulpd  %ymm4, %ymm1, %ymm7    # ymm7 = 2*A[j] (center)
    vsubpd  %ymm7, %ymm3, %ymm3    # ymm3 = j_diff = A[j-1]+A[j+1] - 2*A[j]

    # i-axis: load i-1 and i+1 planes
    movq    %rbx, %rsi
    subq    %r13, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm0          # ymm0 = A[i-1][j][k..k+3]
    
    movq    %rbx, %rsi
    addq    %r13, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm2          # ymm2 = A[i+1][j][k..k+3]
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm0 = A[i-1]+A[i+1]
    vmulpd  %ymm4, %ymm1, %ymm7    # ymm7 = 2*A[i]
    vsubpd  %ymm7, %ymm3, %ymm7    # ymm7 = i_diff

    # Sum all diffs
    vaddpd  %ymm6, %ymm3, %ymm0    # ymm0 = k_diff + j_diff
    vaddpd  %ymm0, %ymm7, %ymm0    # ymm0 = total diff
    vmovupd .Leighth_vec(%rip), %ymm2  # ymm2 = [0.125, 0.125, 0.125, 0.125]
    vmulpd  %ymm2, %ymm0, %ymm0    # * 0.125
    vaddpd  %ymm1, %ymm0, %ymm0    # add center A[k..k+3]
    
    # Store to B
    leaq    (%rdi,%r11,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %r11
    jmp     .Lk_vector_AtoB

.Lk_tail_AtoB:
    cmpq    %r12, %r11
    jg      .Lnext_j_AtoB

.Lk_scalar_AtoB:
    # Compute for single k
    leaq    (%rbx,%r11,8), %rsi    # rsi = A + k*8
    movsd   (%rsi), %xmm0          # xmm0 = A[k]
    movsd   -8(%rsi), %xmm1        # A[k-1]
    movsd   8(%rsi), %xmm2         # A[k+1]
    addsd   %xmm1, %xmm2
    movsd   .Ltwo_scalar(%rip), %xmm3
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm2           # k_diff

    # j-1
    movq    %rbx, %rax
    subq    %r14, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm4
    # j+1
    movq    %rbx, %rax
    addq    %r14, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm5
    addsd   %xmm4, %xmm5
    movsd   (%rsi), %xmm4
    mulsd   %xmm3, %xmm4
    subsd   %xmm4, %xmm5           # j_diff

    # i-1
    movq    %rbx, %rax
    subq    %r13, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm6
    # i+1
    movq    %rbx, %rax
    addq    %r13, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm7
    addsd   %xmm6, %xmm7
    movsd   (%rsi), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm7           # i_diff

    addsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm7
    movsd   .Leighth_scalar(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    movsd   (%rsi), %xmm0
    addsd   %xmm0, %xmm7
    leaq    (%rdi,%r11,8), %rax
    movsd   %xmm7, (%rax)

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
    movq    $1, %r9
    cmpq    %r12, %r9
    jg      .Lnext_tstep

.Li_loop_BtoA:
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax          # rax = B + i*plane

    movq    $1, %r10
    cmpq    %r12, %r10
    jg      .Lnext_i_BtoA

.Lj_loop_BtoA:
    movq    %r10, %r11
    imulq   %r14, %r11
    leaq    (%rax,%r11), %rbx   # rbx = B + i*plane + j*n*8

    # Destination: A + same offset
    movq    %r9, %r11
    imulq   %r13, %r11
    movq    %r10, %rsi
    imulq   %r14, %rsi
    addq    %rsi, %r11
    leaq    (%rdx,%r11), %rdi   # rdi = A + i*plane + j*n*8

    movq    $1, %r11
    cmpq    %r12, %r11
    jg      .Lnext_j_BtoA

    movq    %r12, %rax
    subq    $3, %rax            # rax = n-5

.Lk_vector_BtoA:
    cmpq    %rax, %r11
    jg      .Lk_tail_BtoA

    # Load center row for this k-vector from B
    leaq    (%rbx,%r11,8), %rsi
    vmovupd (%rsi), %ymm1           # ymm1 = B[k..k+3] (center)
    vmovupd -8(%rsi), %ymm0         # ymm0 = B[k-1..k+2]
    vmovupd 8(%rsi), %ymm2          # ymm2 = B[k+1..k+4]

    # k-axis second diff
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm3 = B[k-1]+B[k+1]
    vmovupd .Ltwo_vec(%rip), %ymm4  # ymm4 = [2,2,2,2]
    vmulpd  %ymm4, %ymm1, %ymm5    # ymm5 = 2*B[k]
    vsubpd  %ymm5, %ymm3, %ymm6    # ymm6 = k_diff

    # j-axis
    movq    %rbx, %rsi
    subq    %r14, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm0          # ymm0 = B[j-1][k..k+3]
    
    movq    %rbx, %rsi
    addq    %r14, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm2          # ymm2 = B[j+1][k..k+3]
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm3 = B[j-1]+B[j+1]
    vmulpd  %ymm4, %ymm1, %ymm7    # ymm7 = 2*B[j]
    vsubpd  %ymm7, %ymm3, %ymm3    # ymm3 = j_diff

    # i-axis
    movq    %rbx, %rsi
    subq    %r13, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm0          # ymm0 = B[i-1][j][k..k+3]
    
    movq    %rbx, %rsi
    addq    %r13, %rsi
    leaq    (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm2          # ymm2 = B[i+1][j][k..k+3]
    vaddpd  %ymm0, %ymm2, %ymm3    # ymm0 = B[i-1]+B[i+1]
    vmulpd  %ymm4, %ymm1, %ymm7    # ymm7 = 2*B[i]
    vsubpd  %ymm7, %ymm3, %ymm7    # ymm7 = i_diff

    # Sum all diffs
    vaddpd  %ymm6, %ymm3, %ymm0    # ymm0 = k_diff + j_diff
    vaddpd  %ymm0, %ymm7, %ymm0    # ymm0 = total diff
    vmovupd .Leighth_vec(%rip), %ymm2  # ymm2 = [0.125, 0.125, 0.125, 0.125]
    vmulpd  %ymm2, %ymm0, %ymm0    # * 0.125
    vaddpd  %ymm1, %ymm0, %ymm0    # add center B[k..k+3]
    
    # Store to A
    leaq    (%rdi,%r11,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %r11
    jmp     .Lk_vector_BtoA

.Lk_tail_BtoA:
    cmpq    %r12, %r11
    jg      .Lnext_j_BtoA

.Lk_scalar_BtoA:
    leaq    (%rbx,%r11,8), %rsi
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   .Ltwo_scalar(%rip), %xmm3
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm2

    movq    %rbx, %rax
    subq    %r14, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm4
    movq    %rbx, %rax
    addq    %r14, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm5
    addsd   %xmm4, %xmm5
    movsd   (%rsi), %xmm4
    mulsd   %xmm3, %xmm4
    subsd   %xmm4, %xmm5

    movq    %rbx, %rax
    subq    %r13, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm6
    movq    %rbx, %rax
    addq    %r13, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm7
    addsd   %xmm6, %xmm7
    movsd   (%rsi), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm7

    addsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm7
    movsd   .Leighth_scalar(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    movsd   (%rsi), %xmm0
    addsd   %xmm0, %xmm7
    leaq    (%rdi,%r11,8), %rax
    movsd   %xmm7, (%rax)

    incq    %r11
    cmpq    %r12, %r11
    jle     .Lk_scalar_BtoA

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
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size heat3d, .-heat3d

.section .rodata
.align 32
.Ltwo_vec:
    .double 2.0, 2.0, 2.0, 2.0
.Leighth_vec:
    .double 0.125, 0.125, 0.125, 0.125
.align 8
.Ltwo_scalar:
    .double 2.0
.Leighth_scalar:
    .double 0.125
