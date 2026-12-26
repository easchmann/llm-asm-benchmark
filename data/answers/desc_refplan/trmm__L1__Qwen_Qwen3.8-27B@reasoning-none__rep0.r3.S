    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Prologue: save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r13          # r13 = m
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r11          # r11 = A
    movq    %rcx, %r10          # r10 = B
    # alpha is in xmm0

    # Compute n & ~3 for vector part
    movq    %r14, %r12
    andq    $-4, %r12           # r12 = n & -4 (largest multiple of 4 <= n)

    # Broadcast alpha to ymm0
    # xmm0 contains alpha in low 64 bits, high 64 bits undefined
    # Use vmovddup to broadcast the low double to all four lanes
    vmovddup %xmm0, %ymm0

    # i = 0
    xorl    %r9d, %r9d          # r9 = i

.Louter:
    cmpq    %r13, %r9
    jge     .Ldone

    # r8 = B + i*n*8 (row i of B, as byte pointer)
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r10, %rax
    movq    %rax, %r8           # r8 = &B[i][0]

    # Load vector part of B[i] into ymm3 (if r12 > 0)
    # We'll accumulate here: ymm3 = B[i][0..3] initially
    vmovupd (%r8), %ymm3

    # k-loop: k from i+1 to m-1
    # k = i+1
    leaq    1(%r9), %r15        # r15 = k

    # A pointer: A + (k*m + i)*8
    # At k = i+1: A + ((i+1)*m + i)*8
    movq    %r13, %rax
    imulq   %r15, %rax          # (i+1)*m
    addq    %r9, %rax           # (i+1)*m + i
    leaq    0(,%rax,8), %rax    # byte offset: ((i+1)*m + i)*8
    addq    %r11, %rax          # rax = &A[i+1][i]

    # B row k pointer: B + k*n*8
    # At k = i+1: B + (i+1)*n*8
    movq    %r14, %rdx
    imulq   %r15, %rdx          # (i+1)*n
    leaq    0(,%rdx,8), %rdx    # byte offset
    addq    %r10, %rdx          # rdx = &B[i+1][0]

    # Stride in bytes: A stride = m*8, B stride = n*8
    movq    %r13, %rcx
    leaq    0(,%rcx,8), %rcx    # rcx = m*8 (A row stride)
    movq    %r14, %rbx
    leaq    0(,%rbx,8), %rbx    # rbx = n*8 (B row stride)

.Lk_loop:
    cmpq    %r13, %r15
    jge     .Lk_loop_done

    # Load A[k][i] (single double at rax)
    # Broadcast to all 4 lanes of ymm2
    vmovsd  (%rax), %xmm2
    vmovddup %xmm2, %ymm2

    # Vector part: B[i][j] += A[k][i] * B[k][j] for j in [0, r12)
    # Load B[k][0..3]
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    # Advance pointers
    addq    %rcx, %rax          # A pointer += m*8
    addq    %rbx, %rdx          # B row k pointer += n*8
    addq    $1, %r15            # k++

    jmp     .Lk_loop

.Lk_loop_done:
    # Scale row i by alpha: B[i][j] = alpha * B[i][j] for vector part
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)

    # Now handle scalar tail: columns j from r12 to n-1
    # For each such j, we need:
    #   sum = 0
    #   for k from i+1 to m-1: sum += A[k][i] * B[k][j]
    #   B[i][j] = alpha * (B[i][j] + sum)

    # j = r12
    movq    %r12, %r15          # r15 = j

.Lscalar_tail:
    cmpq    %r14, %r15
    jge     .Lscalar_done

    # Column index j is in r15
    # Load B[i][j]
    movq    %r14, %rax
    imulq   %r9, %rax           # i*n
    addq    %r15, %rax          # i*n + j
    leaq    0(,%rax,8), %rax    # byte offset in B
    addq    %r10, %rax          # &B[i][j]
    vmovsd  (%rax), %xmm1       # B[i][j] in xmm1

    # Accumulate sum over k
    # Use xmm3 for the running sum (we don't need ymm3 anymore for this j)
    vmovsd  %xmm1, %xmm3        # xmm3 = B[i][j], will add products

    # k from i+1 to m-1
    # k = i+1
    leaq    1(%r9), %rax        # rax = k = i+1

    # A pointer for this k: A + (k*m + i)*8
    # B row k pointer: B + k*n + j (i.e., &B[k][j])
    movq    %r13, %rdx
    imulq   %rax, %rdx          # k*m
    addq    %r9, %rdx           # k*m + i
    leaq    0(,%rdx,8), %rdx    # byte offset
    addq    %r11, %rdx          # rdx = &A[k][i]

    # B[k][j] address: B + (k*n + j)*8
    movq    %r14, %rcx
    imulq   %rax, %rcx          # k*n
    addq    %r15, %rcx          # k*n + j
    leaq    0(,%rcx,8), %rcx    # byte offset
    addq    %r10, %rcx          # rcx = &B[k][j]

    # Strides
    # A stride: m*8
    # B stride: n*8
    # We already have rbx = n*8 from before, but let's recompute to be safe
    # Actually rbx was set to n*8 earlier and not modified in the vector loop
    # But wait, rbx was used as B row stride in the vector k-loop. It's still n*8.
    # And rcx was used as A row stride m*8. It's still m*8.
    # But we just overwrote rcx with B[k][j] pointer. Let me use different regs.

    # Let me re-read strides. We have:
    # rcx = m*8 (from before, still valid)
    # rbx = n*8 (from before, still valid)
    # But we just overwrote rcx! Let me fix this.

    # Actually, I overwrote rcx above. Let me use r12 and rbx for strides.
    # r12 = m*8, rbx = n*8 (both were set earlier)
    # Wait, r12 was used for n & -4. Let me check.
    # r12 = n & -4, not m*8. So I need to recompute or save properly.

    # Let me use r12 for A stride (m*8) and rbx for B stride (n*8)
    # But r12 currently holds n & -4. I need a different approach.

    # Let me just compute strides fresh for the scalar loop.
    # A stride = m*8
    # B stride = n*8

    # Recompute:
    # We'll use r12 for A stride and rbx for B stride in this scalar inner loop
    # Save r12 value first? No, r12 = n & -4 is still needed later? No, we're in the scalar tail now.
    # Actually, after the scalar tail, we don't need r12 anymore for this i iteration.
    # But we need it for the next i iteration? No, r12 is computed once at the top.

    # Hmm, let me just use different registers. Let me use r11 temporarily? No, r11 = A base.
    # Let me use %r13 and %r14 carefully. Actually, let me just compute the pointers directly.

    # Let me restart the scalar tail more carefully.

.Lscalar_tail_start:
    # r15 = j (current column)
    # r9 = i (current row)
    # r10 = B base, r11 = A base, r13 = m, r14 = n

    # Load B[i][j]
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %r10, %rax
    vmovsd  (%rax), %xmm3       # xmm3 = B[i][j]

    # k from i+1 to m-1
    leaq    1(%r9), %rax       # rax = k

.Lscalar_k_loop:
    cmpq    %r13, %rax
    jge     .Lscalar_k_done

    # A[k][i] address: A + (k*m + i)*8
    movq    %r13, %rdx
    imulq   %rax, %rdx
    addq    %r9, %rdx
    leaq    0(,%rdx,8), %rdx
    addq    %r11, %rdx         # rdx = &A[k][i]
    vmovsd  (%rdx), %xmm1      # xmm1 = A[k][i]

    # B[k][j] address: B + (k*n + j)*8
    movq    %r14, %rcx
    imulq   %rax, %rcx
    addq    %r15, %rcx
    leaq    0(,%rcx,8), %rcx
    addq    %r10, %rcx         # rcx = &B[k][j]
    vmovsd  (%rcx), %xmm2      # xmm2 = B[k][j]

    # product = A[k][i] * B[k][j]
    vmulsd  %xmm2, %xmm1, %xmm1  # xmm1 = A[k][i] * B[k][j]

    # add to sum
    vaddsd  %xmm1, %xmm3, %xmm3  # xmm3 += product

    addq    $1, %rax             # k++
    jmp     .Lscalar_k_loop

.Lscalar_k_done:
    # Scale by alpha: result = alpha * xmm3
    vmulsd  %xmm0, %xmm3, %xmm3

    # Store back to B[i][j]
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %r10, %rax
    vmovsd  %xmm3, (%rax)

    addq    $1, %r15             # j++
    jmp     .Lscalar_tail

.Lscalar_done:
    # Advance i
    addq    $1, %r9
    jmp     .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size trmm, .-trmm
