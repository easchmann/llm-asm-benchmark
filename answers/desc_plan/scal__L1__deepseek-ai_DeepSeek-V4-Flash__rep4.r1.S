.globl scal
.text

scal:
    # Arguments:
    #   rdi = n (long, number of elements)  
    #   xmm0 = a (double)
    #   rdx = x (double*)

    # No callee-saved registers used, no stack frame needed.

    # Compute number of vector iterations (n / 4) and remainder (n % 4)
    movq    %rdi, %rax          # rax = n
    shrq    $2, %rax            # rax = n / 4 (logical shift for positive n)
    movq    %rdi, %rcx          # rcx = n
    andq    $3, %rcx            # rcx = n % 4 (tail count)

    # Save original a for tail loop
    movapd  %xmm0, %xmm5        # xmm5 = a (for scalar tail)

    # Broadcast a to all 4 lanes of ymm1
    vbroadcastsd %xmm5, %ymm1

    # Main vectorized loop: process groups of 4 doubles
    testq   %rax, %rax          # if n_vec == 0, skip vector loop
    jz      .tail_loop

    # Set up vector loop counter
    movq    %rax, %r8           # r8 = n_vec (loop counter)

.vector_loop:
    vmovupd (%rdx), %ymm2       # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2 # multiply by a
    vmovupd %ymm2, (%rdx)       # store back
    addq    $32, %rdx           # advance pointer by 32 bytes
    decq    %r8
    jnz     .vector_loop

.tail_loop:
    testq   %rcx, %rcx          # if tail count == 0, skip
    jz      .done

.tail_iter:
    movsd   (%rdx), %xmm2       # load scalar double
    mulsd   %xmm5, %xmm2        # multiply by a (using scalar SSE)
    movsd   %xmm2, (%rdx)       # store back
    addq    $8, %rdx            # advance pointer by 8 bytes
    decq    %rcx
    jnz     .tail_iter

.done:
    vzeroupper                  # clear upper YMM state before returning
    ret
