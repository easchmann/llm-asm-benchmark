.text
.globl fft
.type fft, @function

fft:
    # System V: rdi = n, rsi = tw, rdx = x, rcx = y
    # Save caller-saved regs we need
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12   # n
    mov %rsi, %r13   # tw
    mov %rdx, %r14   # x
    mov %rcx, %r15   # y

    # If n == 1, just copy x to y
    cmp $1, %r12
    je .Ldone

    # y[0] = x[0], y[1] = x[1]
    movsd (%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, (%r15)
    movsd %xmm1, 8(%r15)

    # Recursive FFT on first half: fft(n/2, tw, x, y)
    mov %r14, %rdx
    mov %r15, %rcx
    mov %r12, %rdi
    sar $1, %rdi     # n/2
    mov %r13, %rsi
    call fft

    # FFT of second half: input = x + n doubles, output = y + n doubles
    # x + n*8 bytes: use shift to compute
    lea (%r14), %rdx
    mov %r12, %rax
    sal $3, %rax     # rax = n*8
    add %rax, %rdx   # rdx = x + n*8

    lea (%r15), %rcx
    mov %r12, %rax
    sal $3, %rax     # rax = n*8
    add %rax, %rcx   # rcx = y + n*8

    mov %r12, %rdi
    sar $1, %rdi     # n/2
    mov %r13, %rsi
    call fft

    # Now y[0..n/2-1] = FFT of first half (call it A[k])
    # y[n/2..n-1] = FFT of second half (call it B[k])
    # For k = 0 to n/2-1:
    #   t = tw[k] * B[k]
    #   y[k] = A[k] + t
    #   y[k+n/2] = A[k] - t

    # tw[k] is at tw + 16*k bytes (each complex = 16 bytes)
    # B[k] is at y + 8*(k + n/2) = y + 8*k + 4*n bytes
    # A[k] is at y + 8*k

    # Pre-compute offset for B: y + 4*n
    lea (%r15), %r9
    mov %r12, %rax
    sal $2, %rax     # rax = 4*n
    add %rax, %r9    # r9 = y + 4*n

    xor %rax, %rax   # k = 0
    mov %r12, %rbx
    sar $1, %rbx     # rbx = n/2 = number of iterations

.Lloop:
    # Load tw[k]: real at 16*k, imag at 16*k+8
    # Compute 16*k
    mov %rax, %r11
    sal $4, %r11     # r11 = 16*k
    lea (%r13, %r11, 1), %r11  # r11 = tw + 16*k
    movsd (%r11), %xmm0         # tw_re
    movsd 8(%r11), %xmm1        # tw_im

    # Load B[k] from y[k + n/2]: address = r9 + 8*k
    lea (%r9, %rax, 8), %r10   # r10 = y + 4*n + 8*k
    movsd (%r10), %xmm2         # B_re
    movsd 8(%r10), %xmm3        # B_im

    # Load A[k] from y[k]: address = y + 8*k
    lea (%r15, %rax, 8), %r8
    movsd (%r8), %xmm4          # A_re
    movsd 8(%r8), %xmm5         # A_im

    # Compute t = tw * B (complex multiplication)
    # tw = (tw_re, tw_im), B = (B_re, B_im)
    # t_re = tw_re * B_re - tw_im * B_im
    # t_im = tw_re * B_im + tw_im * B_re
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6           # tw_re * B_re
    movsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7           # tw_im * B_im
    subsd %xmm7, %xmm6           # t_re

    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7           # tw_re * B_im
    movsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8           # tw_im * B_re
    addsd %xmm8, %xmm7           # t_im

    # y[k] = A + t
    addsd %xmm6, %xmm4           # A_re + t_re
    addsd %xmm7, %xmm5           # A_im + t_im
    movsd %xmm4, (%r8)
    movsd %xmm5, 8(%r8)

    # y[k+n/2] = A - t
    subsd %xmm6, %xmm2           # A_re - t_re
    subsd %xmm7, %xmm3           # A_im - t_im
    movsd %xmm2, (%r10)
    movsd %xmm3, 8(%r10)

    inc %rax
    cmp %rbx, %rax
    jne .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size fft, .-fft
