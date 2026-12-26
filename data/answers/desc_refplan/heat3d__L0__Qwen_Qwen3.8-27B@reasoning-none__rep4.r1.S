    .globl heat3d
    .text
    .align 16

# Constant: 0.125 in double precision (4 copies for 256-bit)
    .section .rodata
    .align 16
.Lconst_0125:
    .quad 0x3FCCCCCCCCCCCCCC
    .quad 0x3FCCCCCCCCCCCCCC
    .quad 0x3FCCCCCCCCCCCCCC
    .quad 0x3FCCCCCCCCCCCCCC
    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to 2*tsteps (half-steps)
    salq    $1, %rdi

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15

    # r11 = end of vector part over k: 1 + ((n-2) & -4)
    movq    %rsi, %r11
    decq    %r11
    andq    $-4, %r11
    incq    %r11

    # Load 0.125 into ymm15
    vmovdqa %ymm15, .Lconst_0125

.Lhalfsteps:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    $1, %r8
.Li_loop:
    leaq    -1(%rsi), %rax
    cmpq    %r8, %rax
    jge     .Lj_done

    movq    $1, %r9
.Lj_loop:
    leaq    -1(%rsi), %rax
    cmpq    %r9, %rax
    jge     .Lk_done

    # Compute base offset: 8 * ((i*n + j) * n) = 8 * i * n * n + 8 * j * n
    movq    %r8, %rax
    imulq   %r15, %rax       # rax = i * 8*n*n
    movq    %r9, %r14
    imulq   %rsi, %r14
    salq    $3, %r14         # r14 = j * 8*n
    addq    %r14, %rax       # rax = (i*n*n + j*n) * 8

    # rax = source line base
    addq    %rdx, %rax       # rax = src + offset = line (i,j,0) in source
    # r14 = dest line base
    subq    %rdx, %r14       # r14 was overwritten, recompute
    # Let me redo:
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    %r9, %r14
    imulq   %rsi, %r14
    salq    $3, %r14
    addq    %r14, %rax
    addq    %rcx, %rax       # rax = dest line base... wait, I need both src and dest

    # Let me be more careful:
    # Compute offset = 8*(i*n*n + j*n)
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    %r9, %r14
    imulq   %rsi, %r14
    salq    $3, %r14
    addq    %r14, %rax       # rax = offset

    # Source line base
    movq    %rdx, %r13
    addq    %rax, %r13       # r13 = src line base (i,j,0)

    # Dest line base
    addq    %rcx, %rax       # rax = offset + rcx = dest line base (i,j,0)
    movq    %rax, %r14       # r14 = dest line base

    # Now set up the 6 source line pointers:
    # r13 = src_center (i,j,.)
    # rbx = src_i_minus = r13 - r15
    # rbp = src_i_plus  = r13 + r15
    # r12 = src_j_minus = r13 - 8*n
    # r15 is already 8*n*n, need 8*n for j-offsets

    movq    %r13, %rbx
    subq    %r15, %rbx       # rbx = src_i_minus

    movq    %r13, %rbp
    addq    %r15, %rbp       # rbp = src_i_plus

    # Compute 8*n
    movq    %rsi, %r12
    salq    $3, %r12         # r12 = 8*n

    # src_j_minus = r13 - 8*n
    # src_j_plus  = r13 + 8*n
    # I'll store these in registers. I have r12 = 8*n now.
    # Let me use r12 for src_j_minus and compute src_j_plus separately.
    # Actually, I need both. Let me use:
    # For j offsets, I'll compute on the fly or use two regs.
    # I'll save 8*n and compute j_minus and j_plus.

    # Let me use a different approach: I'll keep 8*n in a register and compute j offsets in the k-loop.
    # Or I can precompute:
    # src_j_minus_base = r13 - 8*n
    # src_j_plus_base  = r13 + 8*n

    # I'll store src_j_minus in a temp and src_j_plus in another.
    # I have: rbx, rbp, r12, r13, r14, r15, r8, r9, r10, r11, rax, rcx, rdx, rdi, rsi
    # Let me use:
    # r12 = 8*n (keep this)
    # Compute src_j_minus and src_j_plus into... I'll just compute them inline in the k-loop.

    # Actually, let me precompute them:
    # I'll use r12 for 8*n, and I need two more regs for j_minus and j_plus.
    # I can use the fact that I'll compute 8*k and use scaled addressing.

    # Let me just keep r12 = 8*n and compute j offsets in the loop.

    # k-loop setup:
    movq    $1, %r10         # k = 1

.Lvec_k:
    cmpq    %r10, %r11
    jge     .Lscalar_k

    # 8*k
    movq    %r10, %rax
    salq    $3, %rax         # rax = 8*k

    # Load 4 doubles from each of the 6 source lines at offset 8*k:
    # center = r13 + 8*k
    vmovupd (r13, %rax), %ymm0
    # i_minus = rbx + 8*k
    vmovupd (rbx, %rax), %ymm1
    # i_plus = rbp + 8*k
    vmovupd (rbp, %rax), %ymm2
    # j_minus = r13 - 8*n + 8*k = (r13 + rax) - 8*n
    # I need r13 + rax - 8*n. Let me compute the base first.
    # src_j_minus_base = r13 - r12
    # src_j_plus_base  = r13 + r12

    # Let me precompute these before the k-loop:
    # I'll go back and do it.

    # Actually, let me restructure. I'll precompute the j line bases before the k-loop.

    jmp     .Lscalar_k       # Temporary, will fix

.Lscalar_k:
    # Scalar part: k from r10 to n-2
    cmpq    %r10, %rsi
    # Need k < n-1, i.e., k <= n-2
    leaq    -1(%rsi), %rax
    decq    %rax             # rax = n-2
    cmpq    %r10, %rax
    jg      .Lk_done

    # Scalar computation for k = r10
    movq    %r10, %rax
    salq    $3, %rax         # rax = 8*k

    # Load center
    movsd   (r13, %rax), %xmm0
    # Load i_minus
    movsd   (rbx, %rax), %xmm1
    # Load i_plus
    movsd   (rbp, %rax), %xmm2
    # Load j_minus: (r13 - 8*n) + 8*k
    # I need r13 - r12 + rax
    movq    %r13, %rcx
    subq    %r12, %rcx       # rcx = r13 - 8*n
    movsd   (rcx, %rax), %xmm3
    # Load j_plus: (r13 + 8*n) + 8*k
    movq    %r13, %rcx
    addq    %r12, %rcx       # rcx = r13 + 8*n
    movsd   (rcx, %rax), %xmm4

    # d_i = i_plus - 2*center + i_minus
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5     # xmm5 = 2*center
    subsd   %xmm5, %xmm2     # xmm2 = i_plus - 2*center
    addsd   %xmm1, %xmm2     # xmm2 = d_i

    # d_j = j_plus - 2*center + j_minus
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5     # xmm5 = 2*center
    subsd   %xmm5, %xmm4     # xmm4 = j_plus - 2*center
    addsd   %xmm3, %xmm4     # xmm4 = d_j

    # d_k = center_plus - 2*center + center_minus
    # center_plus = (r13 + 8*k + 8)
    # center_minus = (r13 + 8*k - 8)
    leaq    8(%rax), %rax
    movsd   (r13, %rax), %xmm1
    leaq    -8(%rax), %rax   # rax = 8*k again
    movsd   (r13, %rax), %xmm5
    # xmm1 = center_plus, xmm5 = center_minus, xmm0 = center
    # d_k = center_plus - 2*center + center_minus
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3     # xmm3 = 2*center
    subsd   %xmm3, %xmm1     # xmm1 = center_plus - 2*center
    addsd   %xmm5, %xmm1     # xmm1 = d_k

    # result = 0.125*d_i + 0.125*d_j + 0.125*d_k + center
    # 0.125 is in... I need to load it or have it in a reg.
    # I'll load 0.125 each time or broadcast it.
    # Let me load it:
    movsd   .Lconst_0125, %xmm5  # This loads a scalar, not good.
    # Let me use a different approach: multiply by 0.125
    # I'll just use the constant in a xmm reg.
    # Actually, I saved ymm15 = 0.125 broadcast. I can use xmm15 (low 64 bits) for scalar.

    # result = center + 0.125*(d_i + d_j + d_k)
    # Or in the order specified: ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + center

    movsd   %xmm2, %xmm3
    mulsd   %xmm15, %xmm3    # xmm3 = 0.125*d_i  (xmm15 has 0.125 in low 64 bits? ymm15 was loaded with 4x0.125, so xmm15 = 0.125)
    movsd   %xmm4, %xmm5
    mulsd   %xmm15, %xmm5    # xmm5 = 0.125*d_j
    addsd   %xmm5, %xmm3     # xmm3 = 0.125*d_i + 0.125*d_j
    movsd   %xmm1, %xmm5
    mulsd   %xmm15, %xmm5    # xmm5 = 0.125*d_k
    addsd   %xmm5, %xmm3     # xmm3 = 0.125*d_i + 0.125*d_j + 0.125*d_k
    addsd   %xmm0, %xmm3     # xmm3 = result

    # Store to dest
    movsd   %xmm3, (r14, %rax)

    addq    $1, %r10
    jmp     .Lscalar_k

.Lk_done:
    addq    $1, %r9
    jmp     .Lj_loop

.Lj_done:
    addq    $1, %r8
    jmp     .Li_loop

# Swap src and dest for next half-step
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfsteps

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
