    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments: rdi = n, rsi = a, rdx = out
    # System V calling convention: rdi, rsi, rdx are first three args.
    # Scratch: rax, rcx, rdx, rsi, rdi, r8-r11 are caller-saved.
    # We will use:
    #   r8 = pointer to a (current)
    #   r9 = pointer to out (current)
    #   r10 = remaining count n
    #   rax = running sum
    #   rcx, r11, rdx, rsi = temporaries for scalar loads/adds/stores

    movq    rsi, r8       # r8 = a
    movq    rdx, r9       # r9 = out
    movq    rdi, r10      # r10 = n
    xorl    eax, eax      # rax = 0 (running sum)

.loop_start:
    cmpq    $4, r10
    jl      .tail         # if n < 4, go to tail

    # Unrolled loop for 4 elements
    # Iteration 1:
    movq    r11, (r8)       # r11 = a[0]
    addq    r11, rax        # rax += a[0]
    movq    rax, (r9)       # out[0] = rax

    # Iteration 2:
    movq    rcx, (r8+8)     # rcx = a[1]
    addq    rcx, rax        # rax += a[1]
    movq    rax, (r9+8)     # out[1] = rax

    # Iteration 3:
    movq    rdx, (r8+16)    # rdx = a[2]
    addq    rdx, rax        # rax += a[2]
    movq    rax, (r9+16)    # out[2] = rax

    # Iteration 4:
    movq    rsi, (r8+24)    # rsi = a[3]
    addq    rsi, rax        # rax += a[3]
    movq    rax, (r9+24)    # out[3] = rax

    # Update pointers and count
    addq    $32, r8         # a += 4 elements (32 bytes)
    addq    $32, r9         # out += 4 elements (32 bytes)
    subq    $4, r10         # n -= 4

    jmp     .loop_start

.tail:
    # Handle remaining n (1, 2, or 3)
.tail_loop:
    cmpq    $0, r10
    jle     .end

    movq    r11, (r8)       # r11 = a[i]
    addq    r11, rax        # rax += a[i]
    movq    rax, (r9)       # out[i] = rax

    addq    $8, r8          # a += 1
    addq    $8, r9          # out += 1
    subq    $1, r10         # n -= 1

    jmp     .tail_loop

.end:
    ret

    .size prefix_sum, .-prefix_sum
