# heat3d - 3D heat equation update
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64: rdi=tsteps, rsi=n, rdx=A, rcx=B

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

    # rdi = 2*tsteps (half-steps)
    leaq    0(,%rdi,2), %rdi

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # Load 0.125 broadcast into ymm15
    # 0.125 = 0x3F70000000000000
    vmovapd   .Lconst0125(%rip), %ymm15

    # r11 = vector loop end for k: 1 + ((n-2) & -4)
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    addq    $1, %r11

    # 8*n in a register for j-direction offsets
    movq    %rsi, %r8
    shlq    $3, %r8    # r8 = 8*n

    # n-2 for comparisons
    leaq    -2(%rsi), %r9

    # Main loop over half-steps
    # rdi = number of half-steps remaining
.Lhalfstep_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    # rdx = source, rcx = destination
    # i loop: i from 1 to n-2
    movq    $1, %r14
.Li_loop:
    cmpq    %r9, %r14
    jg      .Lnext_halfstep

    # j loop: j from 1 to n-2
    movq    $1, %r10
.Lj_loop:
    cmpq    %r9, %r10
    jg      .Lnext_i

    # Compute line pointers for (i, j)
    # offset = (i*n + j) * 8*n*n = (i*n + j) * r15
    movq    %r14, %rax
    imulq   %rsi, %rax       # rax = i*n
    addq    %r10, %rax       # rax = i*n + j
    imulq   %r15, %rax       # rax = (i*n+j) * 8*n*n = byte offset

    leaq    0(%rdx,%rax), %rax   # rax = source line start (i, j, 0)
    leaq    0(%rcx,%rax), %r14   # r14 = dest line start (i, j, 0)

    # rax = src + (i,j,0), r14 = dst + (i,j,0)
    # rbx = src + (i-1, j, 0) = rax - r15
    # rbp = src + (i+1, j, 0) = rax + r15
    # r12 = src + (i, j-1, 0) = rax - 8*n
    # r13 = src + (i, j+1, 0) = rax + 8*n

    leaq    -(%r15)(%rax), %rbx  # src (i-1, j, 0)
    leaq    (%r15)(%rax), %rbp   # src (i+1, j, 0)
    leaq    -(%r8)(%rax), %r12   # src (i, j-1, 0)
    leaq    (%r8)(%rax), %r13    # src (i, j+1, 0)

    # k loop
    # Vector part: k from 1 to r11-1 (exclusive), step 4
    movq    $1, %r11    # wait, r11 was already set to vec_end. Let me use a different register.
    # Actually, I need to recompute r11 since I used it earlier. Let me restructure.
    # Let me use r11 for vec_end and a different register for k.

    # Recompute vec_end since we're in a tight loop
    # Actually, let me save vec_end before the i/j loops
    # For now, let me just use the value from before. But I overwrote r11 with k.
    # Let me use a dedicated register. Let me use r12 for vec_end temporarily? No, r12 is used.
    # Let me just recompute it quickly.

    # Actually, I realize I have a naming conflict. Let me use:
    # r9 = n-2 (for loop bounds)
    # r11 = vec_end = 1 + ((n-2) & -4)  -- this was set before the i loop
    # But I overwrote it with k=1. Let me save it.

    # Let me restructure: save vec_end in a register that isn't clobbered.
    # I'll use the fact that r8 = 8*n, r9 = n-2, r15 = 8*n*n
    # For vec_end, I can store it in r12 temporarily? No, r12 is used for line j-1.
    # Let me just recompute it each iteration. It's cheap.

    # k loop: vector part
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    addq    $1, %r11    # r11 = vec_end

    movq    $1, %r10    # k = 1
    cmpq    %r11, %r10
    jge     .Lk_scalar_start

.Lk_vec_loop:
    # c = rax + 8*k
    vmovupd   0(%rax,%r10,8), %ymm0    # center (4 doubles)

    # Load neighbors for i-direction
    vmovupd   0(%rbp,%r10,8), %ymm1    # i+1
    vmovupd   0(%rbx,%r10,8), %ymm2    # i-1

    # d_i = (i+1) + (i-1) - 2*center
    vaddpd    %ymm1, %ymm2, %ymm3      # ymm3 = (i+1) + (i-1)
    vsubpd    %ymm0, %ymm3, %ymm3      # ymm3 = (i+1) + (i-1) - center
    vsubpd    %ymm0, %ymm3, %ymm3      # ymm3 = d_i

    # d_j
    vmovupd   0(%r13,%r10,8), %ymm4    # j+1
    vmovupd   0(%r12,%r10,8), %ymm5    # j-1
    vaddpd    %ymm4, %ymm5, %ymm4      # ymm4 = (j+1) + (j-1)
    vsubpd    %ymm0, %ymm4, %ymm4      # ymm4 = (j+1) + (j-1) - center
    vsubpd    %ymm0, %ymm4, %ymm4      # ymm4 = d_j

    # d_k: (k+1) - 2*center + (k-1)
    vmovupd   8(%rax,%r10,8), %ymm5    # k+1
    vmovupd   -8(%rax,%r10,8), %ymm1   # k-1
    vaddpd    %ymm5, %ymm1, %ymm5      # ymm5 = (k+1) + (k-1)
    vsubpd    %ymm0, %ymm5, %ymm5      # ymm5 = (k+1) + (k-1) - center
    vsubpd    %ymm0, %ymm5, %ymm5      # ymm5 = d_k

    # result = center + 0.125 * (d_i + d_j + d_k)
    vaddpd    %ymm3, %ymm4, %ymm3      # ymm3 = d_i + d_j
    vaddpd    %ymm5, %ymm3, %ymm3      # ymm3 = d_i + d_j + d_k
    vmulpd    %ymm15, %ymm3, %ymm3     # ymm3 = 0.125 * (d_i + d_j + d_k)
    vaddpd    %ymm0, %ymm3, %ymm3      # ymm3 = center + 0.125*(...)

    # Store to destination
    vmovupd   %ymm3, 0(%r14,%r10,8)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lk_vec_loop

.Lk_scalar_start:
    # Scalar part: k from current r10 to n-2 inclusive
    cmpq    %r9, %r10
    jge     .Lnext_j

.Lk_scalar_loop:
    # c = rax + 8*k
    vmovsd    0(%rax,%r10,8), %xmm0

    # di
    vmovsd    0(%rbp,%r10,8), %xmm1
    vmovsd    0(%rbx,%r10,8), %xmm2
    vaddsd    %xmm1, %xmm2, %xmm3
    vsubsd    %xmm0, %xmm3, %xmm3
    vsubsd    %xmm0, %xmm3, %xmm3    # xmm3 = di

    # dj
    vmovsd    0(%r13,%r10,8), %xmm4
    vmovsd    0(%r12,%r10,8), %xmm5
    vaddsd    %xmm4, %xmm5, %xmm4
    vsubsd    %xmm0, %xmm4, %xmm4
    vsubsd    %xmm0, %xmm4, %xmm4    # xmm4 = dj

    # dk
    vmovsd    8(%rax,%r10,8), %xmm5
    vmovsd    -8(%rax,%r10,8), %xmm1
    vaddsd    %xmm5, %xmm1, %xmm5
    vsubsd    %xmm0, %xmm5, %xmm5
    vsubsd    %xmm0, %xmm5, %xmm5    # xmm5 = dk

    # result = c + 0.125*(di+dj+dk)
    vaddsd    %xmm3, %xmm4, %xmm3
    vaddsd    %xmm5, %xmm3, %xmm3
    vmulsd    %xmm15, %xmm3, %xmm3
    vaddsd    %xmm0, %xmm3, %xmm3

    vmovsd    %xmm3, 0(%r14,%r10,8)

    addq    $1, %r10
    cmpq    %r9, %r10
    jl      .Lk_scalar_loop

.Lnext_j:
    addq    $1, %r10
    jmp     .Lj_loop

.Lnext_i:
    addq    $1, %r14
    jmp     .Li_loop

.Lnext_halfstep:
    # Swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size heat3d, .-heat3d

.section .rodata
.Lconst0125:
    .quad 0x3F70000000000000
    .quad 0x3F70000000000000
    .quad 0x3F70000000000000
    .quad 0x3F70000000000000
.section .text
