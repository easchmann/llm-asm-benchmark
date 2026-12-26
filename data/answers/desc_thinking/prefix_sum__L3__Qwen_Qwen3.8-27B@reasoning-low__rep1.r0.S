    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n, rsi = a, rdx = out

    mov     r8, rsi             # r8 = pointer to a[i]
    mov     r9, rdx             # r9 = pointer to out[i]
    xor     r10, r10            # r10 = running total T = 0
    mov     rcx, rdi            # rcx = remaining element count

.loop:
    cmp     rcx, $1
    jb      .done               # 0 elements left
    je      .single             # 1 element left

    # Load a pair of 64-bit elements: xmm0 = [a[i], a[i+1]]
    movdqu  xmm0, (r8)

    # Compute local inclusive prefix: [a[i], a[i] + a[i+1]]
    #   psrldq $8 gives [0, a[i]], then add
    movdqu  xmm1, xmm0
    psrldq  xmm1, $8
    paddq   xmm0, xmm1          # xmm0 = [a[i], a[i]+a[i+1]]

    # Add the running total T (broadcast to both lanes)
    movq    xmm1, r10           # xmm1 = [T, 0]
    punpcklqdq xmm1, xmm1      # xmm1 = [T, T]
    paddq   xmm0, xmm1          # xmm0 = [T+a[i], T+a[i]+a[i+1]]

    # Store the two results
    movdqu  (r9), xmm0

    # Update running total: T_new = T + a[i] + a[i+1] = high 64 bits of xmm0
    punpckhqdq xmm0, xmm0      # xmm0 = [T_new, T_new]
    movq    r10, xmm0           # r10 = T_new

    # Advance to next pair
    add     r8, $16
    add     r9, $16
    sub     rcx, $2
    jmp     .loop

.single:
    # Handle the final odd element
    mov     r11, (r8)
    add     r10, r11
    mov     (r9), r10
    ret

.done:
    ret

    .size prefix_sum, .-prefix_sum
