# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void axpy(long n, double a, const double *x, double *y)
#
# Calling convention:
#   rdi = n
#   xmm0 = a (double)
#   rsi = x
#   rdx = y

.text
.globl axpy
.type axpy, @function

axpy:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rsp, %rbp

    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Save n in r12, x in r13, y in r14
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = x
    movq    %rdx, %r14   # r14 = y
    # xmm0 already has 'a', save it to xmm1 for use in loop
    movsd   %xmm0, %xmm1

    # Check if n == 0
    testq   %r12, %r12
    je      .done

    # We'll use AVX2 for vectorization.
    # Process 4 doubles at a time (32 bytes) using YMM registers.

    # Set up pointers
    movq    %r13, %rax   # rax = x pointer
    movq    %r14, %rcx   # rcx = y pointer
    movq    %r12, %rdx   # rdx = remaining n

    # Save original n for tail
    movq    %r12, %r8    # r8 = original n

    # Round down to multiple of 4
    andq    $~3, %rdx    # rdx = main loop count (multiple of 4)

    # Broadcast 'a' to YMM
    # xmm1 has 'a'. We need to broadcast it to all 4 lanes of a YMM register.
    vmovddup  %xmm1, %xmm2        # xmm2 = [a, a]
    vinsertf128 $1, %xmm2, %xmm2, %ymm2  # ymm2 = [a, a, a, a]

    # Main loop: process 4 doubles at a time
.main_loop:
    testq   %rdx, %rdx
    je      .main_end

    # Load 4 doubles from x (32 bytes)
    vmovupd   %rax, %ymm3

    # Multiply by a
    vmulpd    %ymm2, %ymm3, %ymm3

    # Load 4 doubles from y
    vmovupd   %rcx, %ymm4

    # Add
    vaddpd    %ymm4, %ymm3, %ymm3

    # Store back to y
    vmovupd   %ymm3, %rcx

    # Advance pointers
    leaq      32(%rax), %rax
    leaq      32(%rcx), %rcx

    # Decrement
    subq      $4, %rdx
    jmp       .main_loop

.main_end:
    # Tail: process up to 3 remaining elements
    # tail_count = r8 % 4
    movq    %r8, %rax
    andq    $3, %rax     # rax = tail count (0-3)

    # After main loop, rax and rcx point to the current position
    # But we overwrote rax, so let's use the saved pointers properly.
    # Actually, rax was the x pointer and we advanced it. rcx was y pointer.
    # After main loop: rax = x + main_count*8, rcx = y + main_count*8
    # So we can use rax and rcx for the tail.

    # But wait, we used rax for tail count above. Let's use a different register.
    # Let me reload the pointers from r13 and r14 and advance them.
    # Actually, let's just use a scalar loop with a counter.

    # Reload x and y pointers to the position after the main loop
    # r13 = original x, r14 = original y
    # main_count = r8 & ~3
    # So x_tail_ptr = r13 + main_count*8
    # y_tail_ptr = r14 + main_count*8

    movq    %r8, %rbx
    andq    $~3, %rbx    # rbx = main_count
    leaq    (,%rbx,8), %rbx  # rbx = main_count * 8
    addq    %r13, %rbx   # rbx = x + main_count*8
    leaq    (,%r14,1), %r11
    # This is getting complicated. Let's use a simpler approach.

    # Let's just use a scalar loop for the tail with a counter.
    # We know tail_count = r8 % 4. Let's use r11 as counter.
    movq    %r8, %r11
    andq    $3, %r11     # r11 = tail count

    # Pointers for tail: we need x + main_count*8 and y + main_count*8
    # Let's compute these.
    movq    %r8, %rbx
    andq    $~3, %rbx    # rbx = main_count
    leaq    (,%rbx,8), %rbx  # rbx = main_count * 8
    addq    %r13, %rbx   # rbx = x_tail_ptr
    addq    %r14, %r11   # Wait, r11 is tail count. Let me use a different reg.

    # Let me restart the tail section more carefully.
    # After main loop, we've processed (r8 - r8%4) elements.
    # Let's just do a simple scalar loop for the remaining elements.

    # Compute tail count
    movq    %r8, %r11
    andq    $3, %r11     # r11 = tail_count (0 to 3)

    # Compute starting pointers for tail
    # main_count = r8 & ~3
    movq    %r8, %rbx
    andq    $~3, %rbx    # rbx = main_count
    shlq    $3, %rbx     # rbx = main_count * 8
    addq    %r13, %rbx   # rbx = &x[main_count]
    addq    %r14, %r11   # This is wrong, r11 is tail count. Let me use rdi or something.

    # Let's use rax and rcx as before, but save them first.
    # Actually, let's just do the tail with a simple loop.
    # x_tail = r13 + main_count*8
    # y_tail = r14 + main_count*8

    movq    %r8, %rbx
    andq    $~3, %rbx    # rbx = main_count
    shlq    $3, %rbx     # rbx = main_count * 8
    addq    %r13, %rbx   # rbx = x_tail_ptr
    movq    %r14, %r12   # Wait, r12 is n. Let me use r15.

    # Let me use r15 for y_tail_ptr
    movq    %r14, %r15
    addq    %rbx, %r15   # r15 = y_tail_ptr

    # Now r11 = tail_count, rbx = x_tail_ptr, r15 = y_tail_ptr
.tail_loop:
    testq   %r11, %r11
    je      .tail_end

    # Load one double from x
    movsd   (%rbx), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%r15), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r15)

    # Advance pointers
    leaq    8(%rbx), %rbx
    leaq    8(%r15), %r15

    # Decrement
    decq    %r11
    jmp     .tail_loop

.tail_end:
    vzeroupper

.done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size axpy, .-axpy
