    .text
    .globl histogram
    .type histogram, @function

// void histogram(long n, const long *data, long nbins, long *hist)
// rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    // Save the hist pointer in r8 (caller-saved).
    movq    %rcx, %r8          // r8 = hist
    // Save n in r10 (caller-saved).
    movq    %rdi, %r10         // r10 = n

    // Zero out the hist array using rep stosq.
    // Destination: r8 (hist).
    // Count: rdx (nbins) - move it to rcx.
    movq    %rdx, %rcx         // rcx = nbins
    movq    %r8, %rdi          // rdi = hist
    xorl    %eax, %eax         // rax = 0 (value to store)
    rep stosq                  // zero nbins qwords (hist[0..nbins-1] = 0)

    // Loop over the data array.
    testq   %r10, %r10
    jz      .Ldone             // if n == 0, skip loop (though n >= 1, for safety)

.Lloop:
    movq    (%rsi), %rax       // load data[i] (index)
    addq    $8, %rsi           // advance data pointer
    incq    (%r8,%rax,8)       // hist[data[i]]++
    decq    %r10               // i--
    jnz     .Lloop

.Ldone:
    ret
    .size histogram, .-histogram
