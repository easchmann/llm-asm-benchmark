    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # %rdi = n, %rsi = a, %rdx = out

    mov     %rsi, %r8           # r8 = pointer to a[i]
    mov     %rdx, %r9           # r9 = pointer to out[i]
    xor     %r10, %r10          # r10 = running total T = 0
    mov     %rdi, %rcx          # rcx = remaining element count

.loop:
    cmp     $1, %rcx
    jb      .done               # 0 elements left
    je      .single             # 1 element left

    # Load a pair of 64-bit elements: xmm0 = [a[i], a[i+1]]
    movdqu  (%r8), %xmm0

    # Compute local inclusive prefix: [a[i], a[i] + a[i+1]]
    movdqu  %xmm0, %xmm1
    pslldq  $8, %xmm1           # xmm1 = [0, a[i]]
    paddq   %xmm1, %xmm0        # xmm0 = [a[i], a[i]+a[i+1]]

    # Add the running total T (broadcast to both lanes)
    movq    %r10, %xmm1         # xmm1 = [T, 0]
    punpcklqdq %xmm1, %xmm1    # xmm1 = [T, T]
    paddq   %xmm1, %xmm0        # xmm0 = [T+a[i], T+a[i]+a[i+1]]

    # Store the two results
    movdqu  %xmm0, (%r9)

    # Update running total: T_new = T + a[i] + a[i+1] = high 64 bits of xmm0
    punpckhqdq %xmm0, %xmm0    # xmm0 = [T_new, T_new]
    movq    %xmm0, %r10         # r10 = T_new

    # Advance to next pair
    add     $16, %r8
    add     $16, %r9
    sub     $2, %rcx
    jmp     .loop

.single:
    # Handle the final odd element
    mov     (%r8), %r11
    add     %r11, %r10
    mov     %r10, (%r9)
    ret

.done:
    ret

    .size prefix_sum, .-prefix_sum
