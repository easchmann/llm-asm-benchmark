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

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    imulq   $2, %rdi, %rdi          # rdi = 2*tsteps (half-steps)

    # r15 = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15                # r15 = 8*n*n

    # Load 0.125 into ymm15
    vbroadcastsd .Lcst(%rip), %ymm15

    # r11 = 1 + ((n-2) & -4)  for vector k range
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    incq    %rax
    movq    %rax, %r11

    # Outer loop over half-steps
.Lhalf_loop:
    # i loop: from 1 to n-2
    movq    $1, %r8
.Li_loop:
    cmpq    %rsi, %r8
    jge     .Lhalf_done

    # j loop: from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    cmpq    %rsi, %r9
    jge     .Li_next

    # Compute rax = source line pointer: (i*n + j)*n * 8
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax

    # rax += rdx (source base)
    addq    %rdx, %rax

    # r14 = destination line pointer = same offset in rcx
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # rbx = rax - r15 (i-1)
    movq    %rax, %rbx
    subq    %r15, %rbx
    # rbp = rax + r15 (i+1)
    movq    %rax, %rbp
    addq    %r15, %rbp

    # 8*n in a register for j±1
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n

    # r12 = rax - 8*n (j-1)
    movq    %rax, %r12
    subq    %r13, %r12

    # r13 = rax + 8*n (j+1)   (now r13 is used as pointer)
    addq    %r13, %r13?  
    # No, compute separately:
    movq    %rax, %r13
    addq    %rsi, %r13
    shlq    $3, %r13?  
    # Actually r13 = rax + 8*n, so use a temp: 
    # Already have r13 = 8*n, so:
    # We'll recompute cleanly:
    movq    %rax, %r12
    movq    %rax, %r13
    movq    %rsi, %r11_tmp?  
    # Let's do it properly:
    # Use r13 as 8*n, then compute r12 = rax - r13, r13 = rax + r13
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n
    movq    %rax, %r12
    subq    %r13, %r12              # r12 = rax - 8*n (j-1)
    addq    %r13, %rax              # rax = rax + 8*n (j+1), but we want to keep rax as centre
    # Oops, we need rax as centre. Let's store j+1 in a different reg.
    # Use rbp for j+1? No, rbp already used for i+1.
    # We'll use r13 as j+1 pointer, keep rax as centre.
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n
    movq    %rax, %r12
    subq    %r13, %r12              # r12 = rax - 8*n (j-1)
    movq    %rax, %r13
    addq    %r13, %r13?  
    # No, just add 8*n:
    movq    %rax, %r13
    addq    %rsi, %r13
    shlq    $3, %r13?  
    # That doubles again. Let's do it simply:
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n
    movq    %rax, %r12
    subq    %r13, %r12              # r12 = rax - 8*n
    addq    %r13, %rax              # now rax = rax + 8*n, but we need rax as centre
    # So store j+1 in rbp? No, rbp used.
    # We'll use r13 as j+1, keep rax as centre.
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n
    movq    %rax, %r12
    subq    %r13, %r12              # r12 = rax - 8*n (j-1)
    movq    %rax, %r13
    addq    %rsi, %r13
    shlq    $3, %r13                # r13 = rax + 8*n (j+1)
    # Now rax is unchanged as centre.

    # now k loop: vector part for k=1..r11-1 step 4
    movq    $1, %r10
.Lk_vec:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    # load c = [rax + 8*k]
    vmovupd (%rax,%r10,8), %ymm0   # c
    # load up[i+1], up[i-1]
    vmovupd (%rbp,%r10,8), %ymm1   # ip1
    vmovupd (%rbx,%r10,8), %ymm2   # im1
    # d_i = ip1 - (c+c) + im1
    vaddpd  %ymm0, %ymm0, %ymm3
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1

    # load jp1, jm1
    vmovupd (%r13,%r10,8), %ymm2
    vmovupd (%r12,%r10,8), %ymm3
    vaddpd  %ymm0, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2

    # d_k: load k+1 and k-1
    vmovupd 8(%rax,%r10,8), %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd  %ymm0, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3

    # sum d_i + d_j
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:
    # scalar k loop
    cmpq    %rsi, %r10
    jge     .Lj_next

    # compute one element
    movsd   (%rax,%r10,8), %xmm0   # c
    # d_i
    movsd   (%rbp,%r10,8), %xmm1
    movsd   (%rbx,%r10,8), %xmm2
    movapd  %xmm0, %xmm3
    addpd   %xmm0, %xmm3
    subpd   %xmm3, %xmm1
    addpd   %xmm2, %xmm1

    # d_j
    movsd   (%r13,%r10,8), %xmm2
    movsd   (%r12,%r10,8), %xmm3
    movapd  %xmm0, %xmm4
    addpd   %xmm0, %xmm4
    subpd   %xmm4, %xmm2
    addpd   %xmm3, %xmm2

    # d_k
    movsd   8(%rax,%r10,8), %xmm3
    movsd   -8(%rax,%r10,8), %xmm4
    movapd  %xmm0, %xmm5
    addpd   %xmm0, %xmm5
    subpd   %xmm5, %xmm3
    addpd   %xmm4, %xmm3

    # sum and scale
    addpd   %xmm1, %xmm2
    addpd   %xmm3, %xmm2
    mulsd   .Lcst(%rip), %xmm2
    addpd   %xmm0, %xmm2
    movsd   %xmm2, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar

.Lj_next:
    incq    %r9
    jmp     .Lj_loop

.Li_next:
    incq    %r8
    jmp     .Li_loop

.Lhalf_done:
    # swap source and destination (rdx <-> rcx)
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_loop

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
