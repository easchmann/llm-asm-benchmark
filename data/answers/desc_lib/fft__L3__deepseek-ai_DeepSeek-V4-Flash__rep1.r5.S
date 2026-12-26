    .text
    .globl fft
    .type fft, @function

/* 
   void fft(long n, const double *tw, const double *x, double *y)
   - n:      number of complex samples (power of 2, >= 1)
   - tw:     twiddle factors, n/2 complex numbers (interleaved real, imag)
   - x:      input complex array
   - y:      output complex array
*/

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments: %rdi = n, %rsi = tw, %rdx = x, %rcx = y
    
    # If n == 1, copy x[0] to y[0]
    cmpq    $1, %rdi
    jne     .Lfft_recursive
    
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    jmp     .Lfft_done
    
.Lfft_recursive:
    # Save original arguments
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # tw
    movq    %rdx, %r14          # x
    movq    %rcx, %r15          # y
    
    # Save tw for later combine step
    movq    %r13, %r11          # save tw in r11 (callee-saved)
    
    # Allocate space for temp buffer
    # We need 2*n complex numbers (16*n bytes) for temp buffer
    movq    %r12, %rax
    shlq    $4, %rax            # 16*n
    subq    %rax, %rsp
    movq    %rsp, %rbx          # temp buffer
    
    # Loop to create even and odd arrays
    movq    %r12, %rdi
    shrq    $1, %rdi            # n/2
    
    # Create even array: x[0], x[2], x[4], ... -> temp[0..n/2-1]
    xorl    %eax, %eax          # i = 0
.Leven_copy:
    cmpq    %rdi, %rax         # i < n/2 ?
    jge     .Leven_copy_done
    
    # copy x[2*i] and x[2*i+1] to temp[i]
    movq    %rax, %r8
    shlq    $1, %r8            # 2*i
    movq    %r8, %r9
    shlq    $4, %r9            # 32*i
    
    movq    %rax, %r10
    shlq    $4, %r10           # 16*i
    
    movsd   (%r14,%r9), %xmm0   # x[2*i].real
    movsd   8(%r14,%r9), %xmm1  # x[2*i].imag
    movsd   %xmm0, (%rbx,%r10)
    movsd   %xmm1, 8(%rbx,%r10)
    
    incq    %rax
    jmp     .Leven_copy
.Leven_copy_done:
    
    # Create odd array: x[1], x[3], x[5], ... -> temp[n/2..n-1]
    # Calculate offset for odd array: temp + 16*(n/2)
    movq    %rdi, %rax
    shlq    $4, %rax            # 16*(n/2)
    addq    %rbx, %rax          # odd_base pointer
    movq    %rax, %r8           # save odd_base
    
    xorl    %eax, %eax          # i = 0
.Lodd_copy:
    cmpq    %rdi, %rax
    jge     .Lodd_copy_done
    
    # copy x[2*i+1] to odd[i]
    movq    %rax, %r9
    shlq    $1, %r9
    incq    %r9                 # 2*i+1
    movq    %r9, %r10
    shlq    $4, %r10            # 32*i+16
    
    movq    %rax, %r9
    shlq    $4, %r9             # 16*i
    
    movsd   (%r14,%r10), %xmm0   # x[2*i+1].real
    movsd   8(%r14,%r10), %xmm1  # x[2*i+1].imag
    movsd   %xmm0, (%r8,%r9)
    movsd   %xmm1, 8(%r8,%r9)
    
    incq    %rax
    jmp     .Lodd_copy
.Lodd_copy_done:
    
    # Recursive call: fft(n/2, tw+1, even_array, y)
    movq    %rdi, %rax          # n/2
    movq    %r13, %rsi
    addq    $16, %rsi           # tw+1
    movq    %rbx, %rdx          # even array = temp
    movq    %r15, %rcx          # y
    movq    %rax, %rdi          # n/2
    call    fft
    
    # Recursive call: fft(n/2, tw+1, odd_array, y + n/2)
    movq    %rdi, %rax          # n/2 (still in rdi from previous call)
    movq    %r13, %rsi
    addq    $16, %rsi           # tw+1
    movq    %r8, %rdx           # odd array = temp + 16*(n/2)
    movq    %rax, %r9
    shlq    $4, %r9             # 16*(n/2)
    addq    %r15, %r9           # y + 16*(n/2)
    movq    %r9, %rcx
    movq    %rax, %rdi          # n/2
    call    fft
    
    # Combine: for k=0..n/2-1
    # y[k] = even[k] + tw[k] * odd[k]
    # y[k+n/2] = even[k] - tw[k] * odd[k]
    
    movq    %r12, %rdi          # n
    shrq    $1, %rdi            # n/2
    xorl    %eax, %eax          # k = 0
    
    # Calculate odd_base = y + 16*(n/2)
    movq    %rdi, %r9
    shlq    $4, %r9             # 16*(n/2)
    addq    %r15, %r9           # odd_base
    
.Lcombine:
    cmpq    %rdi, %rax
    jge     .Lcombine_done
    
    # Load even[k] = y[k] (already computed)
    movq    %rax, %r8
    shlq    $4, %r8             # 16*k
    movsd   (%r15,%r8), %xmm0   # even.re
    movsd   8(%r15,%r8), %xmm1  # even.im
    
    # Load odd[k] = y[k+n/2] (already computed)
    movsd   (%r9,%r8), %xmm2    # odd.re
    movsd   8(%r9,%r8), %xmm3   # odd.im
    
    # Load twiddle: tw[k] (using original tw saved in r11)
    movsd   (%r11,%r8), %xmm4   # tw.re
    movsd   8(%r11,%r8), %xmm5  # tw.im
    
    # Compute t = odd * tw
    # t.re = odd.re*tw.re - odd.im*tw.im
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # odd.re*tw.re
    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # odd.im*tw.im
    subsd   %xmm7, %xmm6        # t.re
    
    # t.im = odd.re*tw.im + odd.im*tw.re
    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        # odd.re*tw.im
    movsd   %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        # odd.im*tw.re
    addsd   %xmm8, %xmm7        # t.im
    
    # Compute new y[k] = even + t
    movsd   %xmm0, %xmm8
    addsd   %xmm6, %xmm8        # y[k].re = even.re + t.re
    movsd   %xmm1, %xmm9
    addsd   %xmm7, %xmm9        # y[k].im = even.im + t.im
    
    # Compute y[k+n/2] = even - t
    movsd   %xmm0, %xmm10
    subsd   %xmm6, %xmm10       # y[k+n/2].re = even.re - t.re
    movsd   %xmm1, %xmm11
    subsd   %xmm7, %xmm11       # y[k+n/2].im = even.im - t.im
    
    # Store back
    movsd   %xmm8, (%r15,%r8)   # y[k].re
    movsd   %xmm9, 8(%r15,%r8)  # y[k].im
    
    movsd   %xmm10, (%r9,%r8)   # y[k+n/2].re
    movsd   %xmm11, 8(%r9,%r8)  # y[k+n/2].im
    
    incq    %rax
    jmp     .Lcombine
.Lcombine_done:
    
    # Restore stack
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lfft_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size fft, .-fft
.section .note.GNU-stack,"",@progbits
