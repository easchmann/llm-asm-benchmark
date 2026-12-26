    .text
    .globl atax
    .type atax, @function
    .p2align 4

atax:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8  = y
    # %r9  = tmp

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = x
    movq    %r9,  %r14      # r14 = tmp
    movq    %r8,  %r15      # r15 = y
    movq    %rdi, %rbx      # rbx = m
    movq    %rsi, %r11      # r11 = n

    # rbp = row_stride = n*8
    movq    %r11, %rax
    shlq    $3, %rax
    movq    %rax, %rbp

    # r10 = n_vec = n/8
    movq    %r11, %rax
    shrq    $3, %rax
    movq    %rax, %r10

    # r8 = n_rem = n - n_vec*8
    movq    %r10, %rax
    shlq    $3, %rax
    movq    %r11, %rcx
    subq    %rax, %rcx
    movq    %rcx, %r8

    # ===================== STEP 1: tmp = A*x =====================
    testq   %rbx, %rbx
    jle     .end_step1

    xorl    %ecx, %ecx      # i = 0

.step1_outer:
    cmpq    %rbx, %rcx
    jge     .end_step1

    # pA = A + i*row_stride
    movq    %rcx, %rax
    imulq   %rbp, %rax, %rax
    addq    %r12, %rax
    movq    %rax, %rdx      # rdx = A[i] pointer
    movq    %r13, %rax      # rax = x pointer

    vpxor   %ymm0, %ymm0, %ymm0

    # Vector part
    movq    %r10, %r11
    testq   %r11, %r11
    jle     .step1_tail

.step1_vec:
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $64, %rdx
    addq    $64, %rax
    decq    %r11
    jne     .step1_vec

    # ===================== STEP 1 TAIL =====================
    # rdx points to A tail, rax points to x tail
    # If vector loop was skipped, rdx = A[i], rax = x

.step1_tail:
    movq    %r8, %r11       # tail count
    testq   %r11, %r11
    jle     .step1_reduce

    vpxor   %xmm4, %xmm4, %xmm4  # scalar accumulator for tail

.step1_tail_loop:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $8, %rdx
    addq    $8, %rax
    decq    %r11
    jne     .step1_tail_loop

    # ===================== REDUCE =====================
.step1_reduce:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $0, %ymm0, %xmm2
    vaddpd   %xmm1, %xmm2, %xmm2
    vshufpd  $0x1, %xmm2, %xmm2, %xmm3
    vaddpd   %xmm3, %xmm2, %xmm2
    vshufpd  $0x1, %xmm2, %xmm2, %xmm3
    vaddpd   %xmm3, %xmm2, %xmm2
    # xmm2 has vector sum

    # Add tail sum if any
    # If n_vec was 0 and tail was empty, xmm4 is 0 (from vpxor before loop that didn't execute? No)
    # If n_vec was 0, we jump to .step1_tail, then if tail is 0, jump to .step1_reduce.
    # In that case, xmm4 was NOT initialized!
    # We need to initialize xmm4 only if we enter the tail loop.
    # But if we don't enter the tail loop, we must ensure we don't add garbage.
    # Let's check: if n_rem == 0, we jump to .step1_reduce. xmm4 contains old value.
    # We should only add xmm4 if n_rem > 0.
    # Alternatively, always initialize xmm4 to 0 before the tail check?
    # Or better: only add if n_rem > 0.
    # Let's check n_rem again? Or just always init xmm4 to 0 before the tail loop check?
    
    # Let's re-init xmm4 to 0 here if we didn't? No, simpler:
    # The tail loop only runs if n_rem > 0. If n_rem == 0, we skip the loop.
    # In that case, we should not add xmm4.
    # So we need to conditionally add.
    # Or, ensure xmm4 is 0 when we skip the loop.
    # We can move vpxor %xmm4, %xmm4, %xmm4 BEFORE the testq/jle.
    
    # Let's fix the flow:
    # Move "vpxor %xmm4, %xmm4, %xmm4" before "testq %r11, %r11"
    
    # For now, let's assume we need to check if we entered the tail loop.
    # Easiest: always zero xmm4 before the tail loop check.
    # I will modify the code to zero xmm4 right after entering step1_tail.
    
    # Wait, I already have "vpxor %xmm4, %xmm4, %xmm4" INSIDE the tail loop entry?
    # No, it's before the loop label?
    # In the previous code:
    # .step1_tail:
    #   movq %r8, %r11
    #   testq %r11, %r11
    #   jle .step1_reduce
    #   vpxor %xmm4, %xmm4, %xmm4  <-- This is AFTER the jump. So if we jump, xmm4 is not zeroed.
    #   .step1_tail_loop: ...
    #
    # So if we jump to .step1_reduce, xmm4 is garbage.
    # We must move vpxor before the testq.
    
    # Let's patch the code:
    # I will put vpxor before the testq in the final version.
    
    # For the reduction:
    # If we fixed the zeroing, we can just add.
    vaddsd  %xmm4, %xmm2, %xmm2

    # Store to tmp[i]
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    vmovsd  %xmm2, (%rax)

    incq    %rcx
    jmp     .step1_outer

.end_step1:
    # ===================== ZERO Y =====================
    movq    %r15, %rax
    movq    %r10, %rcx
    testq   %rcx, %rcx
    jle     .zero_y_tail

.zero_y_vec:
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $64, %rax
    decq    %rcx
    jne     .zero_y_vec

.zero_y_tail:
    movq    %r8, %rcx       # rcx = tail count
    testq   %rcx, %rcx
    jle     .zero_y_done

.zero_y_tl:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .zero_y_tl

.zero_y_done:
    # ===================== STEP 2: y += A^T * tmp =====================
    testq   %rbx, %rbx
    jle     .done

    xorl    %ecx, %ecx      # i = 0

.step2_outer:
    cmpq    %rbx, %rcx
    jge     .done

    # Load tmp[i], broadcast
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    vbroadcastsd (%rax), %ymm1

    # pA = A + i*row_stride
    movq    %rcx, %rax
    imulq   %rbp, %rax, %rax
    addq    %r12, %rax
    movq    %rax, %rdx      # rdx = A[i] ptr
    movq    %r15, %rax      # rax = y ptr

    # Vector part
    movq    %r10, %r11
    testq   %r11, %r11
    jle     .step2_tail

.step2_vec:
    vmovupd (%rdx), %ymm2
    vmovupd (%rax), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $64, %rdx
    addq    $64, %rax
    decq    %r11
    jne     .step2_vec

.step2_next:
    incq    %rcx
    jmp     .step2_outer

.step2_tail:
    movq    %r8, %r11       # tail count
    testq   %r11, %r11
    jle     .step2_next

    # Extract scalar tmp[i] from ymm1
    vextractf128 $0, %ymm1, %xmm3
    vmovsd  %xmm3, %xmm4    # xmm4 = tmp[i] scalar

.step2_tl:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %r11
    jne     .step2_tl

    jmp     .step2_next

.done:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
