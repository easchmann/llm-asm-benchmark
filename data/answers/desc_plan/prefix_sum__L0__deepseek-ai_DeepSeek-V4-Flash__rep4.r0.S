    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax              # s = 0

    movq    %rdi, %r8               # r8 = n (save original)
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4 (vector iteration count)
    je      .L_tail                 # if n < 4, skip vector loop

.L_vector_loop:
    vmovdqu (%rsi), %ymm4           # load 4 longs from a
    vpbroadcastq %rax, %ymm5        # broadcast current scalar sum s
    vpaddq  %ymm4, %ymm5, %ymm0     # sum_vec = a[i] + s
    vmovdqu %ymm0, (%rdx)           # store to out

    vpextrq $3, %ymm0, %rax         # s = sum_vec[3] (prefix sum of 4 elements)
    
    addq    $32, %rsi               # advance a pointer
    addq    $32, %rdx               # advance out pointer
    decq    %rcx
    jnz     .L_vector_loop

.L_tail:
    # compute remaining = n - 4*num_vec, where num_vec = original n/4
    # r8 = n, rcx=0 now. We'll use r9 for remaining.
    movq    %r8, %r9
    andq    $3, %r9                 # r9 = n % 4 (0..3)
    jz      .L_done                 # if no remainder, done

    # ensure rsi/rdx point to the first remaining element
    # (they already do if vector loop ran; if n<4 they point to start)
    # rsi, rdx are already correct for tail.

.L_tail_loop:
    movq    (%rsi), %r11            # load a[i]
    addq    %r11, %rax              # s += a[i]
    movq    %rax, (%rdx)            # out[i] = s
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .L_tail_loop

.L_done:
    vzeroupper                      # clear upper ymm halves (optional, good practice)
    ret
