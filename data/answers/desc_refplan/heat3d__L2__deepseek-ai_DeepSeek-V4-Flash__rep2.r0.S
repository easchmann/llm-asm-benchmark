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
    subq    $8, %rsp               # keep stack aligned

    # rdi = tsteps (must multiply by 2 to get half-steps)
    shlq    $1, %rdi               # rdi = 2 * tsteps

    # Set up pointer scaling
    movq    %rsi, %rax
    imulq   %rsi, %rax             # n * n
    movq    %rax, %r15
    shlq    $3, %r15               # r15 = 8 * n * n

    # Broadcast 0.125 into ymm15
    vbroadcastsd .Lhalf_inv, %ymm15

.Lhalf_step_loop:
    # rdx = source, rcx = dest
    # for i from 1 to n-2
    movq    $1, %r8               # i = 1
    leaq    -2(%rsi), %r9         # loop bound for i and j: n-2

.Li_loop:
    cmpq    %r9, %r8
    jg      .Lend_half_step        # if i > n-2, done

    # j loop
    movq    $1, %r9               # j = 1
.Lj_loop:
    cmpq    $-2, %r9              # compare with n-2 (but n-2 is already in r9; need to store separately)
    # Actually, we need n-2 value again. Let's recompute.
    # We'll use r10 for j and keep n-2 in r9 as before.

    # For clarity, recompute n-2 into r10 for the j loop bound
    movq    %rsi, %r10
    subq    $2, %r10              # n-2

.Lj_loop:
    cmpq    %r10, %r9
    jg      .Lnext_i

    # Compute offset for current (i,j): byte offset = ((i*n + j)*n)*8
    # rax = i*n + j
    movq    %r8, %rax
    imulq   %rsi, %rax            # i*n
    addq    %r9, %rax             # i*n + j
    imulq   %rsi, %rax            # (i*n+j)*n
    shlq    $3, %rax              # *8 -> byte offset

    # Source line pointers
    # rdx = source base
    leaq    (%rdx,%rax), %rax     # source line (i,j,0)

    # regs:
    # rbx = source - n (i-1 plane)
    movq    %rax, %rbx
    subq    %r15, %rbx

    # rbp = source + r15 (i+1 plane)
    leaq    (%rax,%r15), %rbp

    # Compute n*8 for j-1/j+1 lines
    movq    %rsi, %r12
    shlq    $3, %r12              # r12 = 8*n
    movq    %rax, %r13            # copy
    subq    %r12, %r13            # r13 = source - 8*n (j-1 line)

    movq    %rax, %r14            # will use r14 for dest line pointer later
    addq    %r12, %r14            # r14 = source + 8*n (j+1 line)

    # Save source line pointer in r12? Actually r12 and r13 are used.
    # We'll use:
    # r12 = j-1 line, r13 = j+1 line
    # But we already used r12 = 8*n. Need to redo:
    movq    %rsi, %r12
    shlq    $3, %r12
    movq    %rax, %r13
    subq    %r12, %r13            # r13 = source - 8*n (j-1)
    movq    %rax, %r12
    addq    %r12, %r12            # r12 = source + 8*n (j+1) (since r12 was 8*n)

    # Destination line pointer
    movq    %rcx, %r14
    addq    %rax, %r14            # r14 = dest + same offset (but rax already includes offset)

    # Now rax points to source centre (i,j,0)
    # rbx = i-1 line, rbp = i+1 line, r13 = j-1, r12 = j+1

    # Vector loop over k from 1 to end_v
    movq    $1, %r10              # k = 1
    leaq    -2(%rsi), %r11        # n-2
    addq    $1, %r11              # n-1
    movq    %r11, %r11
    andq    $-4, %r11             # largest multiple of 4 <= n-1
    movq    $1, %r10

.Lk_vector:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    # Load centre vector: c = [ A(i,j,k), A(i,j,k+1), A(i,j,k+2), A(i,j,k+3) ]
    vmovupd (%rax,%r10,8), %ymm0

    # D_i: from i+1 line
    vmovupd (%rbp,%r10,8), %ymm1
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1   # i+1 + i-1
    vsubpd  %ymm0, %ymm0, %ymm2           # -2*c (two subtractions later)
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1           # d_i = line_iplus + line_iminus - 2*c

    # D_j: from j+1 and j-1
    vmovupd (%r12,%r10,8), %ymm2
    vaddpd  (%r13,%r10,8), %ymm2, %ymm2   # j+1 + j-1
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2           # d_j

    # D_k: from (k+1) and (k-1) in same line
    vmovupd 8(%rax,%r10,8), %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3 # k+1 + k-1
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3           # d_k

    # Sum d_i + d_j
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1           # sum of diffs
    vmulpd  %ymm15, %ymm1, %ymm1          # *0.125
    vaddpd  %ymm0, %ymm1, %ymm1           # c + 0.125*sum
    vmovupd %ymm1, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vector

.Lk_scalar:
    cmpq    %r11, %r10
    jge     .Ldone_k

    # Scalar code (one element)
    movsd   (%rax,%r10,8), %xmm0
    # d_i
    movsd   (%rbp,%r10,8), %xmm1
    addsd   (%rbx,%r10,8), %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    # d_j
    movsd   (%r12,%r10,8), %xmm2
    addsd   (%r13,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    # d_k
    movsd   8(%rax,%r10,8), %xmm3
    addsd   -8(%rax,%r10,8), %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    # sum and scale
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   .Lhalf_inv, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar

.Ldone_k:
    incq    %r9                 # j++
    jmp     .Lj_loop

.Lnext_i:
    incq    %r8                 # i++
    jmp     .Li_loop

.Lend_half_step:
    # swap source and dest
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    addq    $8, %rsp
    ret

    .section .rodata
.Lhalf_inv:
    .double 0.125
    .size heat3d, .-heat3d
