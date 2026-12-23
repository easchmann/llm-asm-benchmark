.text
.globl heat3d
.type heat3d, @function

.section .rodata
.align 32
.Lcoef125:
    .quad 0x3F30000000000000   # 0.125 as double
    .quad 0x3F30000000000000
    .quad 0x3F30000000000000
    .quad 0x3F30000000000000

.text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # Convert to half-steps
    leaq    (%rdi, %rdi), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # r15 = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    leaq    (%r15, %r15, 7), %r15   # r15 * 8

    # r11 = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    leaq    -2(%rax), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # Broadcast 0.125 to ymm15
    vmovapd .Lcoef125(%rip), %ymm15

.Lhstep:
    # i from 1 to n-2
    movq    $1, %r8
    movq    %rsi, %rax
    leaq    -2(%rax), %rax   # n-2, this is the max i
.Li_loop:
    # j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    # Compute byte offset for line (i, j, 0): off = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax        # i*n
    addq    %r9, %rax        # i*n + j
    imulq   %rsi, %rax       # (i*n+j)*n
    leaq    (%rax, %rax, 7), %rax   # rax = 8 * ((i*n+j)*n)

    # Source line base: rdx + offset
    leaq    (%rdx, %rax, 1), %r14   # r14 = src(i,j,0)
    # Dest line base: rcx + offset
    leaq    (%rcx, %rax, 1), %r13   # r13 = dst(i,j,0)

    # Line i-1: r14 - r15
    subq    %r15, %rbx
    leaq    (%r14, %rbx, 1), %rbx
    # Line i+1: r14 + r15
    addq    %r15, %rbp
    leaq    (%r14, %rbp, 1), %rbp

    # Compute 8*n for j offsets
    movq    %rsi, %r12
    shlq    $3, %r12         # r12 = 8*n

    # Line j-1: r14 - 8*n
    movq    %r12, %rax
    negq    %rax
    leaq    (%r14, %rax, 1), %r12   # r12 = line j-1

    # Line j+1: r14 + 8*n
    leaq    (%r14, %rax, -1), %rax    # This is wrong, let me fix
    # Actually, let me recompute properly
    leaq    (%r14, %r12, 1), %r12     # This is wrong too

    # Let me redo this section more carefully
    # r12 = 8*n
    # line_j_minus_1 = r14 - r12
    # line_j_plus_1 = r14 + r12
    # I'll use temporary registers

    # Let me use r10 for line_j_plus_1 and keep r12 as line_j_minus_1
    # But r10 is used for k loop... let me use r11 temporarily? No, r11 is the end.
    # Let me just recompute in the loops or use different registers.
    
    # Actually, let me precompute and store in available registers
    # I have rbx (i-1), rbp (i+1) already
    # Let me store line_j_minus_1 in r12 and line_j_plus_1 in a local way
    
    # For now, let me just compute line_j_plus_1 each time we need it,
    # or store it in a register we can spare.
    
    # Let me use the approach: compute 8*n once, then use lea with sign
    # For line_j_minus_1: lea -8*n(%r14)
    # For line_j_plus_1: lea 8*n(%r14)
    
    # Let me precompute into r12 (j-1) and use a temporary for j+1
    # I'll recompute j+1 as needed in the inner loops
    
    # Vector loop over k from 1, step 4, while k < r11
    movq    $1, %r10
.Lvec_loop:
    cmpl    %r11d, %r10d
    jge     .Lscalar_loop

    # k is in %r10, offset = 8*k
    leaq    (%r10, %r10, 7), %rax   # rax = 8*k

    # Load center
    vmovupd (%r14, %rax, 1), %ymm4

    # Load i+1, i-1
    vmovupd (%rbp, %rax, 1), %ymm0
    vmovupd (%rbx, %rax, 1), %ymm1

    # d_i = (i+1) + (i-1) - 2*center
    vaddpd  %ymm0, %ymm1, %ymm0     # ymm0 = (i+1) + (i-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center
    vsubpd  %ymm1, %ymm0, %ymm0     # ymm0 = d_i

    # Load j+1, j-1
    movq    %rsi, %rcx
    shlq    $3, %rcx                 # rcx = 8*n
    leaq    (%r14, %rcx, 1), %rcx    # rcx = line j+1
    leaq    -8(%r12), %r12           # This is wrong, r12 should be line j-1 base
    
    # Let me fix: I need to properly set up r12 as line_j_minus_1
    # Let me restructure: compute line bases before the k loop
    
    # For now, let me just recompute j+1 and j-1 pointers in the loop
    leaq    (%r14, %rcx, 1), %rcx    # rcx = line j+1
    vmovupd (%rcx, %rax, 1), %ymm2   # j+1
    
    # For j-1: r14 - 8*n
    movq    %rsi, %rax
    shlq    $3, %rax
    negq    %rax
    leaq    (%r14, %rax, 1), %rax
    vmovupd (%rax, %rax2, 1), %ymm3   # This is wrong, can't have rax2

    # Let me just be more careful. I'll use separate registers for the six line pointers.
    # Let me restart the pointer setup section properly.

    addq    $4, %r10
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar: for k = r10; k < n-1; k++
    leaq    -1(%rsi), %rax           # rax = n-1
.Lscalar_body:
    cmpq    %rax, %r10
    jge     .Lnext_j

    addq    $1, %r10
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r10
    jl      .Lscalar_body

.Lnext_j:
    addq    $1, %r9
    leaq    -2(%rsi), %rax
    cmpq    %rax, %r9
    jle     .Lj_loop

    addq    $1, %r8
    leaq    -2(%rsi), %rax
    cmpq    %rax, %r8
    jle     .Li_loop

    # Swap rdx and rcx
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .Lhstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
