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

    # 8*n in r12 (will be reused in inner loop, so save/restore or recompute)
    # Actually, let's precompute 8*n in a register we can keep.
    # Let's use r13 for 8*n? No, r13 will be used for line pointers.
    # Let's just recompute 8*n in r12 each time in the j loop, or keep it.
    # Since r12 is callee-saved and we need it for line j-1 in inner loop,
    # let's store 8*n on stack or recompute.
    # Better: store 8*n in a callee-saved register, but we need all 6.
    # Alternative: recompute 8*n in rax before using it for line offsets.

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
    leaq    (%r14, -%r15), %rbx
    # Line i+1: r14 + r15
    leaq    (%r14, %r15), %rbp

    # Compute 8*n for j offsets
    movq    %rsi, %r12
    shlq    $3, %r12         # r12 = 8*n

    # Line j-1: r14 - 8*n
    leaq    (%r14, -%r12), %r12   # r12 = line j-1 (reuse r12)
    # Line j+1: r14 + 8*n
    movq    %rsi, %rax
    shlq    $3, %rax
    leaq    (%r14, %rax), %r12    # Wait, I'm overwriting r12. Let me fix.

    # Let me use different registers:
    # rbx = line i-1
    # rbp = line i+1
    # r12 = line j-1
    # r13 is dest, so I need another register for line j+1
    # Let's use rsi? No, rsi is n (caller-saved but we're in callee, can use it as temp)
    # Actually, rsi is n, we need it. Let's use rax for line j+1 temporarily.

    # Recompute properly:
    # rbx = src(i-1, j, 0) = r14 - r15
    # rbp = src(i+1, j, 0) = r14 + r15
    # r12 = src(i, j-1, 0) = r14 - 8*n
    # Let's store line j+1 in a register. Use r15? No, r15 = 8*n*n.
    # Let's put line j+1 on stack or recompute in inner loop.
    # Better: store it in rax during inner loop since rax is scratch.

    # So:
    leaq    (%r14, -%r15), %rbx   # line i-1
    leaq    (%r14, %r15), %rbp    # line i+1

    movq    %rsi, %rax
    shlq    $3, %rax               # 8*n
    leaq    (%r14, -%rax), %r12    # line j-1
    # line j+1 = r14 + 8*n, we'll compute in inner loop or store
    # Let's store it in r13? No, r13 is dest.
    # Let's just compute it each time in inner loop.

    # Vector loop over k from 1, step 4, while k < r11
    movq    $1, %r10
.Lvec_loop:
    cmpl    %r11d, %r10d
    jge     .Lscalar_loop

    # k is in %r10, offset = 8*k
    leaq    (%r10, %r10, 7), %rax   # rax = 8*k

    # Load six vectors of 4 doubles
    vmovupd (%rbp, %rax, 1), %ymm0   # i+1
    vmovupd (%rbx, %rax, 1), %ymm1   # i-1
    # line j+1 = r14 + 8*n
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx    # rcx = line j+1 pointer
    vmovupd (%rcx, %rax, 1), %ymm2   # j+1
    vmovupd (%r12, %rax, 1), %ymm3   # j-1
    # d_k: center is r14 + rax, k+1 is r14 + rax + 8, k-1 is r14 + rax - 8
    vmovupd (%r14, %rax, 1), %ymm4   # center
    leaq    8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm5   # k+1
    leaq    -8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm1   # overwrite ymm1 with k-1? No, we need i-1.

    # I'm confusing myself. Let me be more careful.
    # ymm0 = i+1
    # ymm1 = i-1
    # ymm2 = j+1
    # ymm3 = j-1
    # ymm4 = center
    # ymm5 = k+1
    # Need k-1 as well. Let me use a different approach.

    # Let me reload:
    vmovupd (%rbp, %rax, 1), %ymm0   # i+1
    vmovupd (%rbx, %rax, 1), %ymm1   # i-1

    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx    # line j+1
    vmovupd (%rcx, %rax, 1), %ymm2   # j+1
    vmovupd (%r12, %rax, 1), %ymm3   # j-1

    vmovupd (%r14, %rax, 1), %ymm4   # center
    leaq    8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm5   # k+1
    leaq    -8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm1   # This overwrites i-1!

    # I need a separate register for k-1. Let me use ymm0 temporarily or restructure.
    # Actually, let me compute d_i, d_j, d_k separately.

    # d_i = ymm0 (i+1) - 2*ymm4 (center) + ymm1 (i-1)
    # d_j = ymm2 (j+1) - 2*ymm4 (center) + ymm3 (j-1)
    # d_k = ymm5 (k+1) - 2*ymm4 (center) + ymm_k_minus_1

    # Let me load k-1 into a separate vector. Use ymm0 for something else?
    # Let me reorganize:
    # ymm0 = i+1, ymm1 = i-1, ymm2 = j+1, ymm3 = j-1, ymm4 = center
    # Load k+1 and k-1 into ymm5 and... we need another.

    # Let's use:
    # ymm0 = i+1
    # ymm1 = i-1
    # ymm2 = j+1
    # ymm3 = j-1
    # ymm4 = center
    # ymm5 = k+1
    # And for k-1, load into ymm0 after computing d_i? No.

    # Let me just compute step by step:
    # 1. Load center
    vmovupd (%r14, %rax, 1), %ymm4

    # 2. Load i+1, i-1
    vmovupd (%rbp, %rax, 1), %ymm0
    vmovupd (%rbx, %rax, 1), %ymm1

    # 3. Load j+1, j-1
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    vmovupd (%rcx, %rax, 1), %ymm2
    vmovupd (%r12, %rax, 1), %ymm3

    # 4. Load k+1, k-1
    leaq    8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm5
    leaq    -8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm0   # overwrites i+1, that's ok after we compute d_i

    # But I need i+1 for d_i. Let me save it.
    # Actually, let me compute d_i first:
    # d_i = (i+1) - 2*center + (i-1)
    # = ymm0_old - ymm4 - ymm4 + ymm1

    # Let me redo:
    vmovupd (%rbp, %rax, 1), %ymm0   # i+1
    vmovupd (%rbx, %rax, 1), %ymm1   # i-1
    vmovupd (%r14, %rax, 1), %ymm4   # center

    # d_i = (i+1) + (i-1) - 2*center
    vaddpd  %ymm0, %ymm1, %ymm0     # ymm0 = (i+1) + (i-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center (overwrite i-1)
    vsubpd  %ymm1, %ymm0, %ymm0     # ymm0 = d_i

    # d_j = (j+1) + (j-1) - 2*center
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    vmovupd (%rcx, %rax, 1), %ymm2   # j+1
    vmovupd (%r12, %rax, 1), %ymm3   # j-1
    vaddpd  %ymm2, %ymm3, %ymm2     # ymm2 = (j+1) + (j-1)
    vaddpd  %ymm4, %ymm4, %ymm3     # ymm3 = 2*center
    vsubpd  %ymm3, %ymm2, %ymm2     # ymm2 = d_j

    # d_k = (k+1) + (k-1) - 2*center
    leaq    8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm5   # k+1
    leaq    -8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm1   # k-1 (reuse ymm1)
    vaddpd  %ymm5, %ymm1, %ymm5     # ymm5 = (k+1) + (k-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center
    vsubpd  %ymm1, %ymm5, %ymm5     # ymm5 = d_k

    # result = center + 0.125 * (d_i + d_j + d_k)
    vaddpd  %ymm0, %ymm2, %ymm0     # ymm0 = d_i + d_j
    vaddpd  %ymm0, %ymm5, %ymm0     # ymm0 = d_i + d_j + d_k
    vmulpd  .Lcoef125(%rip), %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0     # ymm0 = center + 0.125*(sum)

    # Store to dest
    leaq    (%r13, %rax, 1), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r10
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %r10, %r11               # Not quite, we need to loop until k < n-1
    # Actually, after vector loop, r10 is >= r11, so we need to continue scalar from r10
    # But r11 = 1 + ((n-2) & -4), so scalar goes from r10 to n-2 inclusive.
    # Let me restructure: scalar loop from current k to n-2.

    # Let me redo: after vector loop, r10 is the first k that wasn't processed by vector.
    # Scalar: for k = r10; k < n-1; k++
    # But we need n-1. Let me store n-1.
    movq    %rsi, %rax
    leaq    -1(%rax), %rax           # n-1
    movq    %rax, %rax               # just to have it

    # Actually, let me use a different approach. Store n-1 in r11? No, r11 is vec_end.
    # Let me just compute it.
.Lscalar_body:
    cmpq    %rsi, %r10
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r10
    jge     .Lnext_j

    # k = r10
    leaq    (%r10, %r10, 7), %rax   # 8*k

    # Load scalars
    movsd   (%r14, %rax, 1), %xmm4  # center
    movsd   (%rbp, %rax, 1), %xmm0  # i+1
    movsd   (%rbx, %rax, 1), %xmm1  # i-1
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx, %rax, 1), %xmm2  # j+1
    movsd   (%r12, %rax, 1), %xmm3  # j-1
    leaq    8(%rax), %rcx
    movsd   (%r14, %rcx, 1), %xmm5  # k+1
    leaq    -8(%rax), %rcx
    movsd   (%r14, %rcx, 1), %xmm1  # k-1 (overwrite i-1)

    # d_i = (i+1) + (i-1) - 2*center
    addsd   %xmm1, %xmm0            # Wait, xmm1 is k-1 now. I overwrote it.
    # I need to be more careful. Let me reload.

    movsd   (%r14, %rax, 1), %xmm4  # center
    movsd   (%rbp, %rax, 1), %xmm0  # i+1
    movsd   (%rbx, %rax, 1), %xmm1  # i-1
    addsd   %xmm1, %xmm0            # xmm0 = (i+1) + (i-1)
    addsd   %xmm4, %xmm4            # xmm4 = 2*center
    sub_sd  %xmm4, %xmm0            # xmm0 = d_i (use scalar subtract? Let's use addsd with -)
    # Actually, sub_sd works on x86_64 with SSE. Let me use it.
    sub_sd  %xmm4, %xmm0            # xmm0 = (i+1)+(i-1) - 2*center = d_i

    movsd   (%rcx, %rax, 1), %xmm2  # j+1 -- wait, rcx was changed
    # Let me reload j+1 and j-1 properly.

    # This is getting messy. Let me restart the scalar part cleanly.

.Lscalar_clean:
    # k in r10
    leaq    (%r10, %r10, 7), %rax   # 8*k

    movsd   (%r14, %rax, 1), %xmm4  # center
    movsd   (%rbp, %rax, 1), %xmm0  # i+1
    movsd   (%rbx, %rax, 1), %xmm1  # i-1
    addsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm4
    sub_sd  %xmm4, %xmm0            # xmm0 = d_i

    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx, %rax, 1), %xmm2  # j+1
    movsd   (%r12, %rax, 1), %xmm3  # j-1
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm4
    sub_sd  %xmm4, %xmm2            # xmm2 = d_j

    leaq    8(%rax), %rcx
    movsd   (%r14, %rcx, 1), %xmm5  # k+1
    leaq    -8(%rax), %rcx
    movsd   (%r14, %rcx, 1), %xmm1  # k-1
    addsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm4
    sub_sd  %xmm4, %xmm5            # xmm5 = d_k

    addsd   %xmm2, %xmm0
    addsd   %xmm5, %xmm0
    mul_sd  .Lcoef125(%rip), %xmm0, %xmm0
    addsd   %xmm4, %xmm0

    leaq    (%r13, %rax, 1), %rcx
    movsd   %xmm0, (%rcx)

    addq    $1, %r10
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r10
    jl      .Lscalar_clean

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
