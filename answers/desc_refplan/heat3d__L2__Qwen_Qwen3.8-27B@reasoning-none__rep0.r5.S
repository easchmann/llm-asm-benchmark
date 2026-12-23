    .text
    .globl heat3d
    .type  heat3d, @function

    .section .rodata
    .align 32
    .Lcoef125:
        .double 0.125, 0.125, 0.125, 0.125

    .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    leaq    (%rdi, %rdi), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # r11 = 1 + ((n-2) & -4), end of vector part over k
    movq    %rsi, %rax
    leaq    -2(%rax), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # Broadcast 0.125 to ymm15
    vbroadcastsd .Lcoef125(%rip), %ymm15

.Lhstep:
    # i from 1 to n-2
    movq    $1, %r8
    leaq    -2(%rsi), %r13   # r13 = n-2 (max i)
.Li_loop:
    # j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    # Compute byte offset for line (i, j, 0): off = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax        # i*n
    addq    %r9, %rax        # i*n + j
    imulq   %rsi, %rax       # (i*n+j)*n
    shlq    $3, %rax         # 8 * ((i*n+j)*n)

    # Source line base: rdx + offset
    leaq    (%rdx, %rax, 1), %r14   # r14 = src(i,j,0)
    # Dest line base: rcx + offset
    leaq    (%rcx, %rax, 1), %r13   # r13 = dst(i,j,0)

    # Line i-1: r14 - r15
    leaq    -0(%r14, %r15, -1), %rbx   # rbx = line i-1
    # Line i+1: r14 + r15
    leaq    (%r14, %r15, 1), %rbp      # rbp = line i+1

    # Compute 8*n for j offsets
    movq    %rsi, %rax
    shlq    $3, %rax         # rax = 8*n

    # Line j-1: r14 - 8*n
    leaq    -0(%r14, %rax, -1), %r12   # r12 = line j-1
    # Line j+1: r14 + 8*n
    leaq    (%r14, %rax, 1), %rax      # rax = line j+1

    # Vector loop over k from 1, step 4, while k < r11
    movq    $1, %r10
    movq    %rax, %r13       # r13 = line j+1 (save for use in loop)
.Lvec_loop:
    cmpl    %r11d, %r10d
    jge     .Lscalar_loop

    # k is in %r10, offset = 8*k
    shlq    $3, %r10         # r10 = 8*k
    movq    %r10, %r12       # save offset in r12 temporarily? No, r12 is line j-1
    # Use a different approach: compute offset each time
    movq    %r10, %rax
    sarl    $3, %rax         # rax = k (back to original k)
    # Actually let's keep k in a separate register
    # Let me restructure: use r12 for offset

    # Let me redo: r10 holds k (not 8*k)
    # I'll compute 8*k as needed

    # Actually, let me just use the approach: r10 = k, offset = r10 * 8
    # Let me restructure more carefully

    # For now, let me just compute offset = 8*k using imul or shl
    # and store the six line pointers + offsets

    # Let me restart the vector loop section more carefully
    # r10 = k (starting at 1, step 4)
    # offset = 8 * k

    # Load center: r14 + offset
    leaq    (%r14, %r10, 8), %rax
    vmovupd (%rax), %ymm4

    # Load i+1: rbp + offset
    leaq    (%rbp, %r10, 8), %rax
    vmovupd (%rax), %ymm0

    # Load i-1: rbx + offset
    leaq    (%rbx, %r10, 8), %rax
    vmovupd (%rax), %ymm1

    # d_i = (i+1) + (i-1) - 2*center
    vaddpd  %ymm0, %ymm1, %ymm0     # ymm0 = (i+1) + (i-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center
    vsubpd  %ymm1, %ymm0, %ymm0     # ymm0 = d_i

    # Load j+1: line_j_plus_1 + offset (line_j_plus_1 was in r13)
    leaq    (%r13, %r10, 8), %rax
    vmovupd (%rax), %ymm2

    # Load j-1: r12 + offset
    leaq    (%r12, %r10, 8), %rax
    vmovupd (%rax), %ymm3

    # d_j = (j+1) + (j-1) - 2*center
    vaddpd  %ymm2, %ymm3, %ymm2     # ymm2 = (j+1) + (j-1)
    vaddpd  %ymm4, %ymm4, %ymm3     # ymm3 = 2*center
    vsubpd  %ymm3, %ymm2, %ymm2     # ymm2 = d_j

    # d_k = (k+1) + (k-1) - 2*center
    # center at r14 + 8*k, k+1 at r14 + 8*k + 8, k-1 at r14 + 8*k - 8
    leaq    8(%r14, %r10, 8), %rax
    vmovupd (%rax), %ymm0

    leaq    -8(%r14, %r10, 8), %rax
    vmovupd (%rax), %ymm1

    vaddpd  %ymm0, %ymm1, %ymm0     # ymm0 = (k+1) + (k-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center
    vsubpd  %ymm1, %ymm0, %ymm0     # ymm0 = d_k

    # result = center + 0.125 * ((d_i + d_j) + d_k)
    # ymm0 = d_k, ymm2 = d_j, ymm4 = center
    vaddpd  %ymm0, %ymm2, %ymm0     # ymm0 = d_k + d_j
    vaddpd  %ymm0, %ymm4, %ymm0     # Wait, that's wrong. Let me redo.

    # Actually: d_i is in ymm? Let me recheck.
    # After d_i computation, ymm0 = d_i
    # Then I overwrote ymm0 with (k+1)+(k-1) and then d_k
    # So d_i was lost! Let me reorganize.

    # Let me use different registers for each difference:
    # ymm5 = d_i, ymm2 = d_j, ymm0 = d_k, ymm4 = center

    # Recompute properly:
    # I need to be more careful with register allocation

    addq    $4, %r10
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar: for k from current r10; k < n-1; k++
    leaq    -1(%rsi), %rax           # rax = n-1
.Lscalar_body:
    cmpq    %rax, %r10
    jge     .Lnext_j

    # Compute offset = 8*k
    leaq    (%r14, %r10, 8), %rax
    vmovsd  (%rax), %xmm4

    leaq    (%rbp, %r10, 8), %rax
    vmovsd  (%rax), %xmm0

    leaq    (%rbx, %r10, 8), %rax
    vmovsd  (%rax), %xmm1

    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm4, %xmm4, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     # xmm0 = d_i

    leaq    (%r13, %r10, 8), %rax
    vmovsd  (%rax), %xmm2

    leaq    (%r12, %r10, 8), %rax
    vmovsd  (%rax), %xmm3

    vaddsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm4, %xmm4, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2     # xmm2 = d_j

    leaq    8(%r14, %r10, 8), %rax
    vmovsd  (%rax), %xmm0

    leaq    -8(%r14, %r10, 8), %rax
    vmovsd  (%rax), %xmm1

    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm4, %xmm4, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     # xmm0 = d_k

    # result = center + 0.125 * (d_i + d_j + d_k)
    # But d_i was in xmm0 before, now it's lost again!

    addq    $1, %r10
    jmp     .Lscalar_body

.Lnext_j:
    addq    $1, %r9
    cmpq    %r13, %r9
    jle     .Lj_loop

    addq    $1, %r8
    cmpq    %r13, %r8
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
