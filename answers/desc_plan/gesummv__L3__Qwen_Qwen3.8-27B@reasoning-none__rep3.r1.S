    .globl gesummv
    .text
    .p2align 4

gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $8, %rsp

    # Args:
    # %rdi=n, %xmm0=alpha, %xmm1=beta
    # %rcx=A, %rdx=B, %r9=tmp
    # x at 8(ORIG_RSP), y at 16(ORIG_RSP)
    # ORIG_RSP = rsp + 88 (10 pushes * 8 + 8 sub)
    # x is at 8(ORIG_RSP) = 96(%rsp)
    # y is at 16(ORIG_RSP) = 104(%rsp)

    # Save pointer args to callee saved registers
    movq    %rdi, %r11          # n
    movq    %rcx, %r12          # A
    movq    %rdx, %r13          # B
    movq    %r9, %r14           # tmp
    movq    96(%rsp), %r15      # x
    movq    104(%rsp), %rbp     # y

    # Save scalar args to xmm registers
    vmovsd  %xmm0, %xmm2        # alpha
    vmovsd  %xmm1, %xmm3        # beta

    # Compute stride = n * 8
    movq    %r11, %r8
    shlq    $3, %r8             # stride = n * 8

    # ----------------------------------------------------------------------
    # Phase 1: Compute tmp[i] = dot(A[i], x)
    # ----------------------------------------------------------------------
    movq    %r12, %rax          # pA_row points to start of current row
    movq    %r14, %rcx          # pTmp points to current tmp[i]
    movq    %r11, %rdx          # i = n

.p1_outer:
    testq   %rdx, %rdx
    je      .p1_done

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0 # vacc = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # rem_sum = 0

    movq    %r11, %r10          # j = n
    movq    %rax, %r9           # pA_curr
    movq    %r15, %rsi          # px_curr = x

    # Vector loop
    cmpq    $4, %r10
    jb      .p1_scalar

.p1_vec:
    vmovapd (%r9), %ymm4        # Load A[i][j..j+3]
    vmovapd (%rsi), %ymm5       # Load x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = A * x
    vaddpd  %ymm4, %ymm0, %ymm0 # vacc += A * x
    addq    $32, %r9
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p1_vec

.p1_scalar:
    testq   %r10, %r10
    je      .p1_reduce

.p1_scalar_loop:
    movsd   (%r9), %xmm4
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1        # rem_sum += A[j]*x[j]
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jne     .p1_scalar_loop

.p1_reduce:
    # Horizontal sum of ymm0
    # ymm0 = [D0, D1, D2, D3]
    # We want D0+D1+D2+D3
    
    # Use haddpd to sum within 128-bit lanes:
    # [D0+D1, D2+D3, D0+D1, D2+D3]
    vhaddpd %ymm0, %ymm0, %ymm0
    
    # Extract high 128 bits: [D2+D3, D0+D1] (actually just the second 128-bit chunk)
    # Wait, vhaddpd result for ymm0:
    # Lanes are independent 128-bit.
    # Low 128: [D0, D1] -> hadd -> [D0+D1, D0+D1]
    # High 128: [D2, D3] -> hadd -> [D2+D3, D2+D3]
    # So ymm0 is [D0+D1, D0+D1, D2+D3, D2+D3]
    
    vextractf128 %xmm4, %ymm0, 1 # xmm4 = [D2+D3, D2+D3]
    vaddpd  %xmm4, %xmm0, %xmm0  # xmm0 = [(D0+D1)+(D2+D3), ...]
                                  # xmm0 lane 0 is the total sum.
    
    # Add remainder
    addsd   %xmm1, %xmm0

    # Store to tmp
    movsd   %xmm0, (%rcx)

    # Advance pointers
    addq    %r8, %rax           # pA_row += stride
    addq    $8, %rcx            # pTmp += 8
    decq    %rdx                # i--
    jmp     .p1_outer

.p1_done:

    # ----------------------------------------------------------------------
    # Phase 2: Compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    # ----------------------------------------------------------------------
    movq    %r13, %rax          # pB_row
    movq    %r14, %rcx          # pTmp (reset to start)
    movq    %rbp, %r15          # pY
    movq    %r11, %rdx          # i = n

.p2_outer:
    testq   %rdx, %rdx
    je      .done

    # Compute dot product of B[i] and x
    vxorpd  %ymm0, %ymm0, %ymm0 # vacc = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # rem_sum = 0

    movq    %r11, %r10          # j = n
    movq    %rax, %r9           # pB_curr
    movq    %r15, %rsi          # Temporarily use r15? No, r15 is pY.
    # We need x base. We saved x in r15? No, r15 is y.
    # Let's re-check register allocation.
    # In prologue:
    # movq 96(%rsp), %r15      # x
    # movq 104(%rsp), %rbp     # y
    # So r15 is x. rbp is y.
    # In Phase 2 start:
    # movq %rbp, %r15          # pY (overwrites x base in r15!)
    # This is a bug in my previous logic. I should keep x in a separate register or reload it.
    # Let's use rsi for px_curr, and load x base from 96(%rsp) each time or keep it in a reg.
    # Let's keep x in a dedicated register, e.g., r14? No, r14 is tmp.
    # Let's just load x base into rsi at the start of each outer iteration.
    # Or better, save x base in a register that isn't clobbered.
    # Let's use r12 for A, r13 for B, r14 for tmp, r15 for y, rbp for ...?
    # Actually, r15 was x in prologue, but then I moved y to r15.
    # Let's fix prologue register assignment to be cleaner.
    # Let's assume:
    # r12 = A
    # r13 = B
    # r14 = tmp
    # r15 = y
    # rbp = x
    # This avoids conflict. Let's swap prologue loads.

    # Correction in code below:
    # I will reload x base from stack or use a different reg.
    # For simplicity in this rewrite, I will load x base into rsi from 96(%rsp) before the inner loop setup.

.p2_inner_setup:
    movq    96(%rsp), %rsi      # px_curr = x

    cmpq    $4, %r10
    jb      .p2_scalar

.p2_vec:
    vmovapd (%r9), %ymm4
    vmovapd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p2_vec

.p2_scalar:
    testq   %r10, %r10
    je      .p2_reduce

.p2_scalar_loop:
    movsd   (%r9), %xmm4
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jne     .p2_scalar_loop

.p2_reduce:
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 %xmm4, %ymm0, 1
    vaddpd  %xmm4, %xmm0, %xmm0
    addsd   %xmm1, %xmm0        # xmm0 = dot(B[i], x)

    # Load tmp[i]
    movsd   (%rcx), %xmm5       # xmm5 = tmp[i]

    # Compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    # alpha is in xmm2, beta is in xmm3
    mulsd   %xmm2, %xmm5        # xmm5 = alpha * tmp[i]
    mulsd   %xmm3, %xmm0        # xmm0 = beta * dot(B[i], x)
    addsd   %xmm0, %xmm5        # xmm5 = result

    # Store to y[i]
    movsd   %xmm5, (%r15)

    # Advance pointers
    addq    %r8, %rax           # pB_row += stride
    addq    $8, %rcx            # pTmp += 8
    addq    $8, %r15            # pY += 8
    decq    %rdx
    jmp     .p2_outer

.done:
    addq    $8, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
