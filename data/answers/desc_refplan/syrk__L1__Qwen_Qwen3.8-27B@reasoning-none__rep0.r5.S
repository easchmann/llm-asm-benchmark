    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    movq    %rdi, %r12           # r12 = n
    movq    %rsi, %r13           # r13 = m
    movq    %rsi, %rbx
    andq    $-4, %rbx            # rbx = m & ~3 (multiple of 4)

    # alpha in xmm0, beta in xmm1
    # We'll save them to stack for later use, but first set up
    # r14 = C pointer, r15 = A row i pointer
    movq    %rdx, %r14           # r14 = C current row start
    movq    %rcx, %r15           # r15 = A row i start

    # Save alpha and beta on stack
    # Use rbp-relative or just use fixed stack positions
    # We'll use the existing stack frame; save at rsp
    # Since we only pushed rbx, rsp points to saved rbx
    # Let's save alpha at 0(%rsp) would overwrite, so let's be careful
    # Actually, let's just keep them in registers and be careful
    # alpha is in xmm0, beta in xmm1. We'll save them to memory.
    
    # Let me restructure: push rbx, then we have 8 bytes of stack for rbx
    # We can save alpha and beta at 8(%rsp) and 16(%rsp) after adjusting
    # But simpler: just use stack slots
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)        # save alpha
    movsd   %xmm1, 8(%rsp)       # save beta

.Louter:
    xorq    %rax, %rax           # rax = i = 0
.Louter_check:
    cmpq    %r12, %rax
    jge     .Ldone

    # For this i, iterate j from 0 to i
    xorq    %rcx, %rcx           # rcx = j = 0
    movq    %r15, %rdx           # rdx = A row j pointer (starts at A[0] for this i)

.Linner:
    cmpq    %rax, %rcx
    ja      .Lnext_i

    # Compute dot product: d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r15 = A[i] pointer, rdx = A[j] pointer
    xorpd   %xmm4, %xmm4         # xmm4 = 0.0 accumulator

    # Vector part: k from 0 to rbx-1, step 4
    xorq    %r8, %r8             # r8 = k (in units of doubles)
.Lvec_loop:
    cmpq    %rbx, %r8
    jge     .Lscalar_tail
    vmovupd (%r15, %r8, 8), %ymm5
    vmovupd (%rdx, %r8, 8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    # Reduce ymm5 to scalar: sum 4 lanes
    vextractf128 $1, %ymm5, %xmm7
    vextractf128 $0, %ymm5, %xmm5
    vaddpd  %xmm7, %xmm5, %xmm5  # xmm5 = [v0+v2, v1+v3]
    vshufpd $0x01, %xmm5, %xmm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5  # xmm5 = [v0+v1+v2+v3, ...]
    addsd   %xmm5, %xmm4
    addq    $4, %r8
    jmp     .Lvec_loop

.Lscalar_tail:
    cmpq    %r13, %r8            # k >= m?
    jge     .Ldot_done
.Lscalar_loop:
    movsd   (%r15, %r8, 8), %xmm5
    movsd   (%rdx, %r8, 8), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    addq    $1, %r8
    cmpq    %r13, %r8
    jl      .Lscalar_loop

.Ldot_done:
    # C[i][j] = beta * C[i][j] + alpha * d
    # C[i][j] is at r14 + 8*j
    # r14 points to start of C[i]
    movsd   (%r14, %rcx, 8), %xmm5
    movsd   8(%rsp), %xmm6       # beta
    mulsd   %xmm6, %xmm5         # beta * C[i][j]
    movsd   (%rsp), %xmm6        # alpha
    mulsd   %xmm4, %xmm6         # alpha * d
    addsd   %xmm6, %xmm5         # result
    movsd   %xmm5, (%r14, %rcx, 8)

    # Advance j
    addq    $1, %rcx
    # rdx += m*8
    movq    %r13, %rax
    imulq   $8, %rax
    addq    %rax, %rdx

    jmp     .Linner

.Lnext_i:
    # Advance i
    addq    $1, %rax
    # r14 += n*8
    movq    %r12, %r9
    imulq   $8, %r9
    addq    %r9, %r14
    # r15 += m*8
    movq    %r13, %r9
    imulq   $8, %r9
    addq    %r9, %r15

    jmp     .Louter_check

.Ldone:
    addq    $16, %rsp
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
