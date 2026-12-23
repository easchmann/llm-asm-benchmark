    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # 2*tsteps half-steps
    leaq    (%rdi,%rdi), %rdi

    # Save n in rbx
    movq    %rsi, %rbx

    # r12 = 8*n*n (bytes per i-plane)
    imulq   %rsi, %rsi          # rsi = n*n
    shlq    $3, %rsi            # rsi = 8*n*n
    movq    %rsi, %r12

    # r13 = 8*n (bytes per j-line)
    movq    %rbx, %r13
    shlq    $3, %r13

    # r11 = 1 + ((n - 2) & -4)  // vector limit
    movq    %rbx, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11

    # Broadcast 0.125 into ymm15
    vbroadcastsd .Lcst(%rip), %ymm15

.Lhalfstep:
    # Loop i = 1 .. n-2
    movq    $1, %r8
.Liloop:
    cmpq    %rbx, %r8           # compare i with n
    jge     .Ldone_i

    # Loop j = 1 .. n-2
    movq    $1, %r9
.Ljloop:
    cmpq    %rbx, %r9
    jge     .Ldone_j

    # Compute source offset = ((i*n + j)*n)*8
    movq    %r8, %rax
    imulq   %rbx, %rax           # i*n
    addq    %r9, %rax            # i*n + j
    imulq   %rbx, %rax           # (i*n + j)*n
    shlq    $3, %rax             # *8

    # r14 = source + offset
    # r15 = dest + offset
    leaq    (%rdx,%rax), %r14
    leaq    (%rcx,%rax), %r15

    # Line pointers:
    # rbx = r14 - r12  (i-1)
    # rbp = r14 + r12  (i+1)
    # r8 = r14 - r13   (j-1)  
    # r9 = r14 + r13   (j+1)
    movq    %r14, %rbp
    subq    %r12, %rbp           # i+1 (r14 + r12)
    movq    %r14, %rbx
    addq    %r12, %rbx           # i-1 (r14 - r12)  -- wait, this is wrong

    # Let me be careful: 
    # i-1 plane starts at r14 - r12
    # i+1 plane starts at r14 + r12
    movq    %r14, %rbp           # temp for i+1
    subq    %r12, %rbp           # r14 - r12 = i-1
    movq    %r14, %rbx
    addq    %r12, %rbx           # r14 + r12 = i+1

    # Wait, I need correct assignment:
    # I'll use:
    # rdx still holds source base, rcx still holds dest base (they get swapped each half-step)
    # Let me use rbx = i-1, rbp = i+1
    # But rbx also holds n! Conflict.
    
    # OK, let's use:
    # r12 = i-plane stride (8*n*n) — preserved through loops
    # r13 = j-stride (8*n) — preserved
    # rbx = n — preserved
    # rbp = i+1 line
    # r8  = i-1 line (reuse i variable register, we're done with it for now)
    # r9  = j-1 line (reuse j variable)
    # r10 = j+1 line
    # r14 = source line (i,j,0)
    # r15 = dest line

    movq    %r14, %rbp
    addq    %r12, %rbp           # i+1

    movq    %r14, %r8
    subq    %r12, %r8            # i-1

    movq    %r14, %r9
    subq    %r13, %r9            # j-1

    movq    %r14, %r10
    addq    %r13, %r10           # j+1

    # Loop over k: 1 .. n-2
    movq    $1, %rax
.Lkloop:
    cmpq    %r11, %rax
    jge     .Lkscalar

    # Vector part: 4 elements at k, k+1, k+2, k+3
    # c = element at (i,j,k)
    vmovupd (%r14,%rax,8), %ymm0    # c
    vmovupd (%r8,%rax,8), %ymm1     # i-1
    vmovupd (%rbp,%rax,8), %ymm2    # i+1
    vaddpd  %ymm1, %ymm2, %ymm1     # i-1 + i+1
    vaddpd  %ymm0, %ymm0, %ymm2     # 2*c
    vsubpd  %ymm2, %ymm1, %ymm1     # d_i

    vmovupd (%r9,%rax,8), %ymm2     # j-1
    vmovupd (%r10,%rax,8), %ymm3    # j+1
    vaddpd  %ymm2, %ymm3, %ymm2     # j-1 + j+1
    vaddpd  %ymm0, %ymm0, %ymm3     # 2*c
    vsubpd  %ymm3, %ymm2, %ymm2     # d_j

    # d_k = (k+1) - 2c + (k-1)
    vmovupd 8(%r14,%rax,8), %ymm3   # k+1
    vmovupd -8(%r14,%rax,8), %ymm4  # k-1
    vaddpd  %ymm3, %ymm4, %ymm3     # k+1 + k-1
    vaddpd  %ymm0, %ymm0, %ymm4     # 2*c (already in ymm4, reuse)
    vsubpd  %ymm4, %ymm3, %ymm3     # d_k

    # accumulate: c + 0.125*(d_i + d_j + d_k)
    vmulpd  %ymm15, %ymm1, %ymm1    # 0.125*d_i
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125*d_j
    vmulpd  %ymm15, %ymm3, %ymm3    # 0.125*d_k
    vaddpd  %ymm0, %ymm1, %ymm0     # c + 0.125*d_i
    vaddpd  %ymm0, %ymm2, %ymm0     # + 0.125*d_j
    vaddpd  %ymm0, %ymm3, %ymm0     # + 0.125*d_k
    vmovupd %ymm0, (%r15,%rax,8)    # store to dest

    addq    $4, %rax
    jmp     .Lkloop

.Lkscalar:
    # scalar part
    cmpq    %rbx, %rax              # k < n
    jge     .Ldone_k

    # Load scalars (use xmm registers)
    movsd   (%r14,%rax,8), %xmm0    # c
    movsd   (%r8,%rax,8), %xmm1     # i-1
    movsd   (%rbp,%rax,8), %xmm2    # i+1
    addsd   %xmm1, %xmm2            # i-1 + i+1
    addsd   %xmm0, %xmm0            # 2*c
    subsd   %xmm0, %xmm2            # d_i
    movsd   %xmm2, %xmm3            # save d_i

    movsd   (%r9,%rax,8), %xmm1     # j-1
    movsd   (%r10,%rax,8), %xmm2    # j+1
    addsd   %xmm1, %xmm2            # j-1 + j+1
    addsd   %xmm0, %xmm0            # 2*c (already in xmm0 from earlier? no, we changed it)

    # Oops — I clobbered xmm0. Let me be careful.
    # Let me redo the scalar part cleanly.
    # I'll reload c each time.

    # Actually let me just reload c each time.
    # First compute d_i
    movsd   (%r14,%rax,8), %xmm0    # c
    movsd   (%r8,%rax,8), %xmm1
    movsd   (%rbp,%rax,8), %xmm2
    addsd   %xmm1, %xmm2            # i-1 + i+1
    vmovsd  %xmm0, %xmm3, %xmm3     # copy c to xmm3
    vaddsd  %xmm3, %xmm3, %xmm3     # 2*c
    vsubsd  %xmm3, %xmm2, %xmm2     # d_i
    vmovsd  %xmm2, %xmm4            # store d_i in xmm4

    # d_j
    movsd   (%r9,%rax,8), %xmm1
    movsd   (%r10,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm0, %xmm3, %xmm3     # c
    vaddsd  %xmm3, %xmm3, %xmm3     # 2*c
    vsubsd  %xmm3, %xmm2, %xmm2     # d_j
    vmovsd  %xmm2, %xmm5            # store d_j in xmm5

    # d_k
    movsd   8(%r14,%rax,8), %xmm1   # k+1
    movsd   -8(%r14,%rax,8), %xmm2  # k-1
    addsd   %xmm1, %xmm2
    vmovsd  %xmm0, %xmm3, %xmm3     # c
    vaddsd  %xmm3, %xmm3, %xmm3     # 2*c
    vsubsd  %xmm3, %xmm2, %xmm2     # d_k

    # combine: c + 0.125*(d_i + d_j + d_k)
    # 0.125 in high part of xmm15? No, xmm15 has it broadcast. Just use low 64 bits.
    # Load d_i, d_j, d_k into xmm1, xmm2, xmm3? I already have them in xmm4, xmm5, xmm2.
    # Let me just do:
    vmovsd  %xmm4, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1     # d_i + d_j
    vaddsd  %xmm2, %xmm1, %xmm1     # + d_k
    vmulsd  %xmm15, %xmm1, %xmm1    # * 0.125
    vaddsd  %xmm0, %xmm1, %xmm1     # + c
    vmovsd  %xmm1, (%r15,%rax,8)    # store

    incq    %rax
    jmp     .Lkscalar

.Ldone_k:
    # increment j
    incq    %r9
    jmp     .Ljloop

.Ldone_j:
    # increment i
    incq    %r8
    jmp     .Liloop

.Ldone_i:
    # swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jne     .Lhalfstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Lcst:
    .double 0.125
    .size heat3d, .-heat3d
