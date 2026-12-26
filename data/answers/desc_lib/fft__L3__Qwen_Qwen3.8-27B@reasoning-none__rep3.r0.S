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
    je .Ldone_copy

    # y[0] = x[0], y[1] = x[1]
    movsd (%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, (%r15)
    movsd %xmm1, 8(%r15)

    # Recursive FFT on first half: fft(n/2, tw, x, y)
    mov %r14, %rdx
    mov %r15, %rcx
    mov $-1, %r8
    shl %r8, 1
    or %r8, %rdx    # dummy, we just need to set up properly
    # Actually let's do it cleanly
    lea (%r14), %rdx
    lea (%r15), %rcx
    mov %r12, %rdi
    sar %rdi, 1     # n/2
    mov %r13, %rsi
    call fft

    # Now y[0..n/2-1] has FFT of first half
    # Copy first half to temp? No, we'll overwrite y with full FFT.
    # We need to compute FFT of second half.
    # second half starts at x + n/2 complex numbers = x + n doubles
    # Let's put second half FFT into y[n/2..n-1] temporarily? 
    # Actually, the standard decimation-in-time algorithm:
    # 1. FFT of even-indexed elements -> y[0..n/2-1]
    # 2. FFT of odd-indexed elements -> y[n/2..n-1]
    # 3. Combine: for k=0..n/2-1: y[k] += tw[k]*y[k+n/2], y[k+n/2] = y[k] - tw[k]*y[k+n/2]
    
    # But wait, the input x is in natural order, not bit-reversed.
    # The standard DIT FFT with natural-order input requires the recursive calls to work on contiguous halves.
    # First half: x[0..n/2-1] (even indices in the full sequence? No, just first half)
    # Second half: x[n/2..n-1] (second half)
    
    # Actually for DIT, we split x into two halves: x[0..n/2-1] and x[n/2..n-1]
    # The DFT of x[k] for k=0..n-1 can be computed as:
    # Y[k] = X_e[k] + tw[k] * X_o[k] for k=0..n/2-1
    # Y[k+n/2] = X_e[k] - tw[k] * X_o[k] for k=0..n/2-1
    # where X_e is DFT of even-indexed elements and X_o is DFT of odd-indexed elements.
    # But that's decimation in frequency!
    
    # For decimation in time with natural order input:
    # We recursively compute FFT of first n/2 elements and last n/2 elements.
    # Then combine.
    
    # So: first call computed FFT of x[0..n/2-1] into y[0..n/2-1]
    # Now compute FFT of x[n/2..n-1] into some temp area.
    # We can use y[n/2..n-1] as temporary storage since we'll overwrite y anyway.
    
    # FFT of second half: input = x + n (doubles), output = y + n (doubles)
    lea (%r14, %r12, 1), %rdx   # x + n*8 = x + 8*n
    lea (%r15, %r12, 1), %rcx   # y + n*8 = y + 8*n
    mov %r12, %rdi
    sar %rdi, 1                  # n/2
    mov %r13, %rsi
    call fft

    # Now y[0..n/2-1] = FFT of first half (call it A[k])
    # y[n/2..n-1] = FFT of second half (call it B[k])
    # For k = 0 to n/2-1:
    #   t = tw[k] * B[k]
    #   y[k] = A[k] + t
    #   y[k+n/2] = A[k] - t

    # tw[k] is at tw + 8*k (since tw has n/2 complex numbers, n doubles total)
    # Let's iterate k from 0 to n/2-1

    xor %rax, %rax       # k = 0
    mov %r12, %rbx
    sar %rbx, 1          # rbx = n/2 = number of iterations

.Lloop:
    # Load tw[k]: real at 16*k, imag at 16*k+8
    lea (%r13, %rax, 16), %r11   # tw + 16*k
    movsd (%r11), %xmm0          # tw_re
    movsd 8(%r11), %xmm1         # tw_im

    # Load B[k] from y[k + n/2]: address = y + 8*(k + n/2) = y + 8*k + 4*n
    lea (%r15, %r12, 4, %rax, 8), %r10   # y + 4*n + 8*k
    # Wait: y + 8*(k + n/2) = y + 8*k + 4*n. Yes.
    movsd (%r10), %xmm2          # B_re
    movsd 8(%r10), %xmm3         # B_im

    # Load A[k] from y[k]: address = y + 8*k
    lea (%r15, %rax, 8), %r9
    movsd (%r9), %xmm4           # A_re
    movsd 8(%r9), %xmm5          # A_im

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
    movsd %xmm4, (%r9)
    movsd %xmm5, 8(%r9)

    # y[k+n/2] = A - t
    subsd %xmm6, %xmm2           # A_re - t_re
    subsd %xmm7, %xmm3           # A_im - t_im
    movsd %xmm2, (%r10)
    movsd %xmm3, 8(%r10)

    inc %rax
    cmp %rbx, %rax
    jne .Lloop

.Ldone_copy:
    # For n==1, we already copied. For n>1, done.
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size fft, .-fft
