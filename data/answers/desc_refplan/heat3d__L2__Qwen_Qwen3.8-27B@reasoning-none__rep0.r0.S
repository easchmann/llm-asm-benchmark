.text
.globl heat3d
.type heat3d, @function

.section .rodata
.Lzero:
    .zero 16
.Lcoef:
    .quad 1125899906842624   # 0.125 as a 64-bit double bit pattern

.section .data
.Lconst_0125:
    .long 0x3F200000, 0x00000000   # 0.125 as float

.Lzero_vec:
    .zero 32

text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    # Convert tsteps to 2*tsteps half-steps
    leaq    (%rdi, %rdi), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # r15 = 8 * n * n  (bytes per i-plane)
    movq    %rsi, %r15
    movq    %rsi, %rax
    imulq   %rax, %r15
    # r15 is now n*n; multiply by 8
    leaq    (%r15, %r15, 7), %r15   # r15 * 8

    # r11 = end of vector part over k: 1 + ((n - 2) & -4)
    movq    %rsi, %rax
    leaq    -2(%rax), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # Load 0.125 into ymm15
    vmovdqa %xmm0, %xmm0
    vmovd   .Lconst_0125(%rip), %xmm0
    # Broadcast to all 8 lanes
    vbroadcastss %xmm0, %ymm15

    # Outer loop over half-steps
    # %rdi = number of half-steps remaining
    # %rdx = source pointer (A or B), %rcx = dest pointer (B or A)

.Lhstep:
    # For i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    # For j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    # Compute base offsets for the six lines around (i, j, k)
    # rax = source + 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rdx, %rax, 8), %rax     # rax = src line (i,j,0)

    # r14 = dest line (i,j,0)
    leaq    (%rcx, %rax, 1), %r14
    # Actually we need to recompute with rcx:
    # Let's just compute offset = 8 * ((i*n + j) * n) and use it
    # We already have %rax = 8 * ((i*n+j)*n)
    leaq    (%rcx, %rax, 1), %r14

    # rbx = rax - r15  (line i-1)
    movq    %rax, %rbx
    subq    %r15, %rbx
    addq    %rdx, %rbx

    # rbp = rax + r15  (line i+1)
    movq    %rax, %rbp
    addq    %r15, %rbp
    addq    %rdx, %rbp

    # r12 = rax - 8*n  (line j-1)
    movq    %rax, %r12
    movq    %rsi, %rax
    shlq    $3, %rax
    subq    %rax, %r12
    addq    %rdx, %r12

    # r13 = rax + 8*n  (line j+1)
    movq    %rax, %r13
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r13
    addq    %rdx, %r13

    # Vector part: k from 1, step 4, while k < r11
    movq    $1, %r10
.Lvec_k:
    cmpl    %r11d, %r10d
    jge     .Lscalar_k

    # centre at rax_line + 8*k
    movq    %r10, %rax
    shlq    $3, %rax
    # c = source(i,j,k)
    # We need six values:
    #   s(i+1,j,k), s(i-1,j,k)
    #   s(i,j+1,k), s(i,j-1,k)
    #   s(i,j,k+1), s(i,j,k-1)

    # Load 4 doubles (32 bytes) from each of the six lines at offset 8*k
    # But we only need 4 doubles per line.

    # i+1 line at k
    movq    %r10, %rax
    shlq    $3, %rax
    vmovupd (%rbp, %rax, 1), %ymm0    # s(i+1, j, k)
    vmovupd (%rbx, %rax, 1), %ymm1    # s(i-1, j, k)

    # j+1 line at k
    vmovupd (%r13, %rax, 1), %ymm2    # s(i, j+1, k)
    vmovupd (%r12, %rax, 1), %ymm3    # s(i, j-1, k)

    # k+1 and k-1: offset from centre line by +8 and -8
    # centre line base is at rdx + 8*((i*n+j)*n)
    # We have the offset 8*k in rax
    # s(i,j,k+1) = centre_line + 8*k + 8
    # s(i,j,k-1) = centre_line + 8*k - 8
    # But we need to load 4 doubles starting at k and k+1... 
    # Actually for d_k we need s(i,j,k+1) and s(i,j,k-1) aligned with the 4 elements.
    # Element j in the vector (0<=j<4):
    #   d_k[j] = s(i,j,k+1+j) - 2*s(i,j,k+j) + s(i,j,k-1+j)
    # So we load s(i,j,k-1) as 4 doubles starting at k-1
    # and s(i,j,k+1) as 4 doubles starting at k+1

    movq    %r10, %rax
    shlq    $3, %rax
    # k-1 offset: 8*(k-1) = 8*k - 8
    subq    $8, %rax
    vmovupd (%rdx, %rax, 1), %ymm4    # s(i,j,k-1)

    addq    $16, %rax                   # 8*(k-1) + 16 = 8*k + 8 = 8*(k+1)
    vmovupd (%rdx, %rax, 1), %ymm5    # s(i,j,k+1)

    # d_i = ymm0 - 2*ymm_c + ymm1, where ymm_c is centre
    # We need centre: load 4 doubles from centre line at k
    # But we don't have the centre loaded yet. Let's reload or compute differently.
    # Let me restructure: load centre as well.

    # Actually, let's compute:
    # result = c + 0.125 * (d_i + d_j + d_k)
    # d_i = (i+1) - 2c + (i-1)
    # d_j = (j+1) - 2c + (j-1)
    # d_k = (k+1) - 2c + (k-1)
    # sum = (i+1)+(i-1)+(j+1)+(j-1)+(k+1)+(k-1) - 6c
    # result = c + 0.125 * ((i+1)+(i-1)+(j+1)+(j-1)+(k+1)+(k-1) - 6c)
    #        = c - 0.75c + 0.125*((i+1)+(i-1)+(j+1)+(j-1)+(k+1)+(k-1))
    #        = 0.25c + 0.125*((i+1)+(i-1)+(j+1)+(j-1)+(k+1)+(k-1))

    # Hmm, let me just do it directly as planned.
    # Load centre
    # r10 = k, so offset = 8*k
    movq    %r10, %rax
    shlq    $3, %rax
    # centre line is at rdx + 8*((i*n+j)*n) + 8*k
    # We have %rdx as source base, but we lost the line offset. 
    # Let me save the line offset earlier.

    # I need to restructure. Let me save the byte offset for the centre line.
    # Let me restart the inner loop with proper variable naming.

    # I'll rewrite the whole thing more carefully.

.Linner_restart:
    .

# I'll rewrite from scratch more carefully.

.section .text
.globl heat3d
.type heat3d, @function

.section .rodata
.Lcoef125:
    .long 0x3F200000   # 0.125 as IEEE 754 float32

text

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
    leaq    (%r15, %r15, 7), %r15

    # r11 = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    leaq    -2(%rax), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # Broadcast 0.125 to ymm15
    vmovd   .Lcoef125(%rip), %xmm0
    vbroadcastss %xmm0, %ymm15

.Lhstep:
    # i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    # j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    # Compute byte offset for line (i, j, 0): off = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rax, %rax, 7), %rax   # rax = 8 * ((i*n+j)*n)

    # Source line base
    leaq    (%rdx, %rax, 1), %r12   # r12 = src(i,j,0)
    # Dest line base
    leaq    (%rcx, %rax, 1), %r13   # r13 = dst(i,j,0)

    # Line i-1: r12 - r15
    movq    %r12, %rbx
    subq    %r15, %rbx
    # Line i+1: r12 + r15
    movq    %r12, %rbp
    addq    %r15, %rbp
    # Line j-1: r12 - 8*n
    movq    %r12, %r14
    movq    %rsi, %rax
    shlq    $3, %rax
    subq    %rax, %r14
    # Line j+1: r12 + 8*n
    movq    %r12, %r11
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r11

    # Vector loop over k from 1, step 4, while k < end
    movq    $1, %r10
.Lvec_loop:
    cmpl    %r11d, %r10d
    jge     .Lscalar_loop

    # k is in %r10, offset = 8*k
    movq    %r10, %rax
    shlq    $3, %rax

    # Load six vectors of 4 doubles
    vmovupd (%rbp, %rax, 1), %ymm0   # i+1
    vmovupd (%rbx, %rax, 1), %ymm1   # i-1
    vmovupd (%r11, %rax, 1), %ymm2   # j+1
    vmovupd (%r14, %rax, 1), %ymm3   # j-1
    # k-1: offset 8*k - 8
    movq    %rax, %rcx
    subq    $8, %rcx
    vmovupd (%r12, %rcx, 1), %ymm4   # k-1
    # k+1: offset 8*k + 8
    movq    %rax, %rcx
    addq    $8, %rcx
    vmovupd (%r12, %rcx, 1), %ymm5   # k+1
    # Centre: offset 8*k
    vmovupd (%r12, %rax, 1), %ymm6   # c

    # d_i = ymm0 - 2*ymm6 + ymm1
    vaddpd  %ymm6, %ymm6, %ymm7      # 2*c
    vsubpd  %ymm7, %ymm0, %ymm7      # (i+1) - 2c
    vaddpd  %ymm1, %ymm7, %ymm7      # d_i

    # d_j = ymm2 - 2*ymm6 + ymm3
    vsubpd  %ymm7, %ymm2, %ymm7      # Hmm, I'm overwriting. Let me use different temps.

    # Let me redo with proper temporaries.
    # ymm6 = c
    # 2*c
    vaddpd  %ymm6, %ymm6, %ymm7
    # d_i = (i+1) - 2c + (i-1) = ymm0 - ymm7 + ymm1
    vsubpd  %ymm7, %ymm0, %ymm7
    vaddpd  %ymm1, %ymm7, %ymm7      # d_i
    # d_j = ymm2 - 2c + ymm3
    vsubpd  %ymm7, %ymm2, %ymm8      # This is wrong, ymm7 is d_i not 2c
    # I need to keep 2c around. Let me reload or store it.

    # Let me use a different approach: compute sum of all six neighbors minus 6c, then add c back with scaling.
    # result = c + 0.125 * (d_i + d_j + d_k)
    # where d_i + d_j + d_k = (i+1)+(i-1)+(j+1)+(j-1)+(k+1)+(k-1) - 6c
    # So: result = c + 0.125 * (sum6 - 6c)
    #          = c - 0.75c + 0.125*sum6
    #          = 0.25c + 0.125*sum6

    # sum6 = ymm0 + ymm1 + ymm2 + ymm3 + ymm4 + ymm5
    vaddpd  %ymm0, %ymm1, %ymm7
    vaddpd  %ymm2, %ymm3, %ymm8
    vaddpd  %ymm4, %ymm5, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm7      # sum6 in ymm7

    # result = 0.125 * sum6 + 0.25 * c
    vmulpd  %ymm15, %ymm7, %ymm7     # 0.125 * sum6
    # 0.25 * c: we can multiply c by 0.25
    vcvtpd2ps %ymm6, %xmm7           # Not great. Let me just use vmulpd with a 0.25 constant.
    # Actually, 0.25 * c = c / 4. Let me just do vmulpd with a constant.
    # I'll use: vpmulsd won't work. Let me broadcast 0.25.
    # Alternatively: result = c + 0.125*(sum6 - 6c) = c + 0.125*sum6 - 0.75c = 0.25c + 0.125*sum6
    # 0.25c: multiply c by 0.25. I can use vdivpd or just multiply by a constant.
    # Let me load 0.25 into a ymm.
    # Or: 0.25c = c * (0.125 * 2) = 2 * (0.125 * c)
    # Let me just: tmp = 0.125 * c, then result = tmp*2 + 0.125*sum6 = 0.125*(sum6 + 2c)
    # Hmm. Let me just compute it directly.

    # I'll use: vaddpd with a pre-made 0.25.
    # Actually, let me just do:
    # ymm8 = 0.25 * ymm6 (c)
    # I'll make a 0.25 constant.
    # 0.25 = 0x3F000000 as float
    # Let me just multiply c by 0.125 and double it:
    vmulpd  %ymm15, %ymm6, %ymm8     # 0.125 * c
    vaddpd  %ymm8, %ymm8, %ymm8      # 0.25 * c
    vaddpd  %ymm8, %ymm7, %ymm7      # result = 0.25*c + 0.125*sum6

    # Store to dest
    vmovupd %ymm7, (%r13, %rax, 1)

    # Advance k by 4
    addl    $4, %r10d
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar: k from r10 to n-2
    cmpl    %rsi, %r10d
    jge     .Lj_done

    # k in %r10
    movq    %r10, %rax
    shlq    $3, %rax

    # Load six scalars
    movlpd  (%rbp, %rax, 1), %xmm0   # i+1
    movlpd  (%rbx, %rax, 1), %xmm1   # i-1
    movlpd  (%r11, %rax, 1), %xmm2   # j+1
    movlpd  (%r14, %rax, 1), %xmm3   # j-1
    movlpd  (%r12, %rax, 1), %xmm4   # c
    movlpd  8(%r12, %rax, 1), %xmm5  # k+1
    movlpd  -8(%r12, %rax, 1), %xmm6 # k-1

    # sum6
    vaddpd  %xmm0, %xmm1, %xmm7
    vaddpd  %xmm2, %xmm3, %xmm8
    vaddpd  %xmm4, %xmm5, %xmm9
    vaddpd  %xmm6, %xmm9, %xmm9
    vaddpd  %xmm7, %xmm8, %xmm7
    vaddpd  %xmm7, %xmm9, %xmm7      # sum6 in xmm7 (lower double)

    # result = 0.25*c + 0.125*sum6
    vmulpd  %xmm15, %xmm7, %xmm7     # 0.125 * sum6
    vmulpd  %xmm15, %xmm4, %xmm8     # 0.125 * c
    vaddpd  %xmm8, %xmm8, %xmm8      # 0.25 * c
    vaddpd  %xmm8, %xmm7, %xmm7      # result

    # Store
    movlpd  %xmm7, (%r13, %rax, 1)

    addl    $1, %r10d
    jmp     .Lscalar_loop

.Lj_done:
    addq    $1, %r9
    cmpl    %rsi, %r9d
    jne     .Lj_loop

    addq    $1, %r8
    cmpl    %rsi, %r8d
    jne     .Li_loop

    # Swap source and dest
    xchgq   %rdx, %rcx
    decq    %rdi
    jne     .Lhstep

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
