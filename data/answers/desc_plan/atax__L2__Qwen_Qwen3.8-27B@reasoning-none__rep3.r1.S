    .text
    .globl atax
    .type atax, @function
    .p2align 4

atax:
    # y = A^T (A x)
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

    # r8 (scratch) = n_rem = n - n_vec*8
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
    decl    %r11
    jne     .step1_vec

    # ===================== STEP 1 TAIL =====================
    # rdx points to A tail, rax points to x tail (already advanced)
    # But we need to handle the case where we skipped vector loop entirely
    # In that case, rdx = A[i], rax = x
    
.step1_tail:
    # Compute tail pointer for x if needed
    # Actually, if we did vector loop, rax is already at x tail
    # If we skipped vector loop (n_vec=0), rax = x base, which is correct for tail starting at 0
    # Wait, if n_vec > 0, rax has been advanced by n_vec*64 bytes.
    # If n_vec == 0, rax is still x base.
    # So rax is always at the correct tail start position.
    # rdx is also at the correct tail start position.
    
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
    decl    %r11
    jne     .step1_tail_loop

    # Add tail sum to ymm0[0]
    vextractf128 $0, %ymm0, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    # We need to put xmm3 back into ymm0[0] and zero out ymm0[4..7]? 
    # No, we just need the total sum. 
    # Let's just store the tail sum into a separate scalar and add after reduction.
    # Actually, simpler: reduce ymm0 to scalar, add tail sum.
    # Let's not modify ymm0. Just remember tail sum in xmm4.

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
    # Note: if n_vec was 0, we initialized xmm4 to 0. So this is safe.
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
    decl    %rcx
    jne     .zero_y_vec
    jmp     .zero_y_done
.zero_y_tail:
    # Zero the remaining n_rem elements
    # rax currently points to y + n_vec*8
    # If we came from vector loop, rax is correct.
    # If n_vec was 0, rax = y base. Correct.
    movq    %r8, %rax       # count
    testq   %rax, %rax
    jle     .zero_y_done
    movq    %r15, %r11      # r11 = y base (we need to reset pointer if we didn't do vec loop? 
                            # No, if n_vec=0, rax=y. If n_vec>0, rax=y+n_vec*8.
                            # But wait, if n_vec=0, we jumped to .zero_y_tail with rax=y.
                            # If n_vec>0, we jumped from vec loop with rax=y+n_vec*8.
                            # So rax is always at the start of the tail.
                            # But we just used rax for count. Let's reload pointer.
    # Actually, in .zero_y_vec we used %rax as pointer. 
    # If we entered .zero_y_tail from the top (n_vec=0), rax=y.
    # If we entered from vec loop, rax=y+n_vec*8.
    # Let's just save the pointer before using rax for count.
    # Let's restructure zeroing to be safe.
    
    # Let's restart zeroing logic cleanly.
    movq    %r15, %r11      # r11 = current y pointer (tail start)
    movq    %r8, %rcx       # rcx = tail count
    testq   %rcx, %rcx
    jle     .zero_y_done
.zero_y_tl:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    addq    $8, %r11
    decl    %rcx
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
    decl    %r11
    jne     .step2_vec
    jmp     .step2_next

.step2_tail:
    # rdx = A tail ptr, rax = y tail ptr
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
    decl    %r11
    jne     .step2_tl

.step2_next:
    incq    %rcx
    jmp     .step2_outer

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
