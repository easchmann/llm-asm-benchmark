    .section .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # System V calling convention: we can clobber %rax, %rcx, %rdx, %rsi, %rdi,
    # %r8, %r9, %r10, %r11
    # We need to preserve %rbx, %rsp, %rbp, %r12, %r13, %r14, %r15

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save callee-saved registers we need
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # Zero out hist[0..nbins-1]
    # We'll use a loop to zero memory. Since nbins can be large, we should
    # zero in chunks. Each long is 8 bytes.
    # Use a loop with rep stos or just a simple loop.
    # Let's use a loop: for i in 0..nbins-1: hist[i] = 0

    movq    $0, %rax
    # %rax = 0, %rdx = 0 (value to store)
    # We need to zero nbins longs = nbins*8 bytes
    # Use a simple loop:
    #   while (remaining > 0) {
    #       if (remaining >= 8) store 8 at once
    #       ...
    # }
    # Actually, let's just use rep stosq.
    # But we need the count in ecx.
    movq    %r14, %rcx      # rcx = nbins (count of longs to zero)
    # rep stosq stores %rdx into (%rdi) and increments %rdi
    # We need %rdi to point to hist
    movq    %r15, %rdi
    xorl    %edx, %edx      # edx = 0 (stosq uses %rdx in 64-bit mode, but it stores the full %rdx; 
                             # actually, in 64-bit mode, stosq stores %rdx)
    # Wait, in 64-bit mode, `stosq` stores the contents of `%rdx` into the memory pointed to by `%rdi`.
    # We need to make sure `%rdx` is 0. We already have `%rdx` = nbins from before? No, we moved it to %r14.
    # Actually, we need to be careful. Let's just set %rdx = 0.
    # But we also need %r14 to still hold nbins. Let me re-think.

    # Let me redo:
    # %r12 = n
    # %r13 = data
    # %r14 = nbins
    # %r15 = hist

    # For zeroing, we'll use a manual loop since we need to be careful about register usage.
    # Actually, let's just use a simple loop with a counter.

    # Zero hist: 
    #   i = 0; while (i < nbins) { hist[i] = 0; i++; }
    # But we can do it more efficiently by zeroing multiple at a time.

    # Let's use:
    #   count = nbins
    #   ptr = hist
    #   while (count > 0) {
    #       if count >= 4: store 4*8=32 bytes of zeros
    #       elif count >= 2: store 2*8=16 bytes
    #       else: store 1*8=8 bytes
    #   }

    # Actually, let's just do a simple loop. nbins is at least 1, and in practice for histograms it's not huge, but let's be safe.

    # Simpler: use rep stosq
    # Save/restore approach:
    # We need %rdx = 0, %rcx = nbins, %rdi = hist

    # Let me use a different approach: save %r14 (nbins) and use %rcx for the count.

    # Actually, I realize I should be more careful. Let me rewrite:

    # %r12 = n
    # %r13 = data  
    # %r14 = nbins
    # %r15 = hist

    # Zero out hist array:
    movq    %r14, %rcx          # rcx = nbins (number of longs)
    movq    %r15, %rdi          # rdi = hist pointer
    xorl    %edx, %edx          # edx = 0 (so rdx = 0)
    # In 64-bit mode, stosq uses %rdx as the source. We need %rdx to be 0.
    # xorl %edx, %edx zeros the upper 32 bits too in 64-bit mode.
    rep stosq                   # Zero out nbins longs
    # After rep stosq: rdi has advanced by nbins*8, rcx = 0, rdx = 0

    # Now do the main loop:
    # for (i = 0; i < n; i++)
    #     hist[data[i]]++

    # %r12 = n
    # %r13 = data
    # %r15 = hist

    testq   %r12, %r12
    jle     .Ldone              # if n <= 0, skip (though n >= 1 per spec)

    xorl    %eax, %eax          # eax = i = 0

.Lloop:
    cmpq    %r12, %rax
    jge     .Ldone              # if i >= n, done

    # Load data[i]
    movq    (%r13,%rax,8), %rcx  # rcx = data[i]

    # hist[rcx]++
    # hist is at %r15, element rcx is at %r15 + rcx*8
    # We need to do hist[rcx] = hist[rcx] + 1
    # Since hist was just zeroed, the first time we hit a bin, it's 0+1=1.
    # But we need to load, increment, store.

    # Actually, we can use lock incq for atomic increment, but the problem says
    # data and hist do not overlap and it's a single-threaded context, so we don't
    # need atomics. A simple load-increment-store is fine.

    movq    (%r15,%rcx,8), %rdx  # rdx = hist[rcx]
    incq    %rdx                  # rdx++
    movq    %rdx, (%r15,%rcx,8)  # hist[rcx] = rdx

    incq    %rax                  # i++
    jmp     .Lloop

.Ldone:
    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size histogram, .-histogram
