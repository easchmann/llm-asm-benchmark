.globl fft
.text
fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save arguments
    mov     %rdi, %r12    # r12 = n
    mov     %rsi, %r13    # r13 = tw
    mov     %rdx, %r14    # r14 = x
    mov     %rcx, %r15    # r15 = y
    
    # Handle n == 1 special case
    cmp     $1, %r12
    je      .fft_n1
    
    # Calculate bits = log2(n)
    mov     $0, %r8       # r8 = bits
    mov     $1, %r9       # r9 = 2^bits
.calc_bits:
    cmp     %r9, %r12
    jle     .bits_done
    inc     %r8
    shl     $1, %r9
    jmp     .calc_bits
    
.bits_done:
    # Bit-reversal permutation
    xor     %r10, %r10    # r10 = i (loop counter)
    
.bitrev_loop:
    cmp     %r10, %r12
    jge     .bitrev_done
    
    # Calculate bit-reversed index
    xor     %r11, %r11    # r11 = r (reversed index)
    xor     %rbx, %rbx    # rbx = b (bit counter)
    
.bitrev_inner:
    cmp     %rbx, %r8
    jge     .bitrev_calc_done
    
    # Extract bit b from i: (i >> b) & 1
    mov     %r10, %rax
    mov     %rbx, %rcx
    shr     %cl, %rax
    and     $1, %rax
    
    # Calculate shift amount: bits - 1 - b
    mov     %r8, %rcx
    dec     %rcx
    sub     %rbx, %rcx
    
    # Set bit in r: r |= (bit << shift)
    shl     %cl, %rax
    or      %rax, %r11
    
    inc     %rbx
    jmp     .bitrev_inner
    
.bitrev_calc_done:
    # Copy x[2*i..2*i+1] to y[2*r..2*r+1]
    # x[2*i] at address r14 + 16*i
    mov     %r10, %rax
    shl     $4, %rax      # multiply by 16 (2 * 8 bytes per double)
    movsd   (%r14, %rax), %xmm0
    movsd   8(%r14, %rax), %xmm1
    
    # y[2*r] at address r15 + 16*r
    mov     %r11, %rax
    shl     $4, %rax      # multiply by 16
    movsd   %xmm0, (%r15, %rax)
    movsd   %xmm1, 8(%r15, %rax)
    
    inc     %r10
    jmp     .bitrev_loop
    
.bitrev_done:
    # Main FFT loop: for (len = 2; len <= n; len *= 2)
    mov     $2, %r9       # r9 = len
    
.fft_len_loop:
    cmp     %r9, %r12
    jl      .fft_done
    
    # half = len / 2
    mov     %r9, %rax
    shr     $1, %rax
    mov     %rax, %r10    # r10 = half
    
    # step = n / len
    mov     %r12, %rax
    xor     %rdx, %rdx
    div     %r9
    mov     %rax, %r8     # r8 = step
    
    # for (s = 0; s < n; s += len)
    xor     %rax, %rax    # rax = s
    
.fft_s_loop:
    cmp     %rax, %r12
    jle     .fft_s_done
    
    # for (j = 0; j < half; j++)
    xor     %rbx, %rbx    # rbx = j
    
.fft_j_loop:
    cmp     %rbx, %r10
    jge     .fft_j_done
    
    # Load twiddle factor: tw[2*j*step..2*j*step+1]
    mov     %rbx, %rcx
    imul    %r8, %rcx     # rcx = j*step
    shl     $4, %rcx      # multiply by 16 (2 * 8 bytes per double)
    
    movsd   (%r13, %rcx), %xmm0  # wr
    movsd   8(%r13, %rcx), %xmm1 # wi
    
    # Calculate pointers: a = y + 2*(s+j), b = y + 2*(s+j+half)
    mov     %rax, %rcx
    add     %rbx, %rcx
    shl     $4, %rcx      # multiply by 16
    mov     %rcx, %r11    # r11 offset to a
    
    mov     %rax, %rcx
    add     %rbx, %rcx
    add     %r10, %rcx
    shl     $4, %rcx      # multiply by 16
    mov     %rcx, %rdx    # rdx offset to b
    
    # Load a[0] and a[1]
    movsd   (%r15, %r11), %xmm2  # a[0]
    movsd   8(%r15, %r11), %xmm3 # a[1]
    
    # Load b[0] and b[1]
    movsd   (%r15, %rdx), %xmm4  # b[0]
    movsd   8(%r15, %rdx), %xmm5 # b[1]
    
    # tr = wr * b[0] - wi * b[1]
    movsd   %xmm0, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6   # xmm6 = tr
    
    # ti = wr * b[1] + wi * b[0]
    movsd   %xmm0, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7   # xmm7 = ti
    
    # b[0] = a[0] - tr
    movsd   %xmm2, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm8, (%r15, %rdx)
    
    # b[1] = a[1] - ti
    movsd   %xmm3, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, 8(%r15, %rdx)
    
    # a[0] = a[0] + tr
    addsd   %xmm6, %xmm2
    movsd   %xmm2, (%r15, %r11)
    
    # a[1] = a[1] + ti
    addsd   %xmm7, %xmm3
    movsd   %xmm3, 8(%r15, %r11)
    
    inc     %rbx
    jmp     .fft_j_loop
    
.fft_j_done:
    add     %r9, %rax
    jmp     .fft_s_loop
    
.fft_s_done:
    shl     $1, %r9       # len *= 2
    jmp     .fft_len_loop
    
.fft_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
.fft_n1:
    # Special case: n == 1, just copy x to y
    movsd   (%rdx), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, 8(%rcx)
    
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
