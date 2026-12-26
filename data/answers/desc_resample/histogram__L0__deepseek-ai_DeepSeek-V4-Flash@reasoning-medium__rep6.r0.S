    .text
    .globl histogram
histogram:
    # Save parameters in callee-saved registers? Not needed, using caller-saved.
    movq    %rdi, %r9       # r9  = n
    movq    %rsi, %r10      # r10 = data pointer
    movq    %rcx, %r8       # r8  = hist pointer

    # Zero hist: set nbins entries to 0 using rep stosq
    movq    %r8, %rdi       # dest = hist
    movq    %rdx, %rcx      # count = nbins
    xorl    %eax, %eax      # value = 0
    rep stosq               # clear hist

    # Process data: for (i=0; i<n; i++) hist[data[i]]++;
    movq    %r9, %rcx       # i = n (loop counter)
    movq    %r10, %rax      # p = data pointer
    testq   %rcx, %rcx
    jz      .Ldone          # if n == 0, skip (n >= 1 given, but safe)

.Lloop:
    movq    (%rax), %rdx    # rdx = data[i]
    incq    (%r8,%rdx,8)    # hist[data[i]]++
    addq    $8, %rax        # p++ (advance pointer by 8 bytes)
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
