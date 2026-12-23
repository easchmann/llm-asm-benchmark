.globl fft
fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Arguments:
    # rdi = n
    # rsi = tw (twiddle factors)
    # rdx = x (input array)
    # rcx = y (output array)
    
    # Save pointers in callee-saved registers
    mov     %rsi, %rbx      # rbx = tw
    mov     %rdx, %r9       # r9 = x
    mov     %rcx, %r8       # r8 = y
    
    # Part 1: Calculate bits = log2(n)
    mov     $0, %r10       # bits = 0
    mov     $1, %r11       # 1 << bits
    
.bit_count_loop:
    cmp     %r11, %rdi
    jle     .bit_count_done
    inc     %r10
    shl     %r11
    jmp     .bit_count_loop
    
.bit_count_done:
    # r10 = bits
    
    # Part 2: Bit-reversal permutation
    xor     %r12, %r12     # i = 0
    
.bit_rev_loop:
    cmp     %r12, %rdi
    jle     .bit_rev_done
    
    # Calculate bit-reversed index
    xor     %r13, %r13     # r = 0
    xor     %r11, %r11     # b = 0
    
.bit_rev_inner:
    cmp     %r11, %r10
    jle     .bit_rev_inner_done
    
    # r |= ((i >> b) & 1) << (bits - 1 - b)
    mov     %r12, %rax
    mov     %r11, %rcx
    shr     %cl, %rax      # rax = i >> b
    and     $1, %rax       # rax &= 1
    
    mov     %r10, %rcx
    sub     %r11, %rcx
    dec     %rcx            # rcx = bits - 1 - b
    shl     %cl, %rax      # rax <<= (bits - 1 - b)
    or      %rax, %r13     # r |= rax
    
    inc     %r11
    jmp     .bit_rev_inner
    
.bit_rev_inner_done:
    # Copy x[2*i] to y[2*r] (copy 2 doubles = 16 bytes)
    mov     %r12, %rax
    shl     $4, %rax       # multiply by 16
    movdqu  (%r9, %rax), %xmm0
    
    mov     %r13, %rax
    shl     $4, %rax       # multiply by 16
    movdqu  %xmm0, (%r8, %rax)
    
    inc     %r12
    jmp     .bit_rev_loop
    
.bit_rev_done:
    # Part 3: FFT butterfly operations
    mov     $2, %r11       # len = 2
    
.len_loop:
    cmp     %r11, %rdi
    jl      .len_loop_done
    
    # half = len / 2
    mov     %r11, %r12
    shr     %r12
    
    # Calculate step = n / len
    mov     %rdi, %rax
    xor     %rdx, %rdx
    div     %r11
    mov     %rax, %r13      # r13 = step
    
    # s = 0
    xor     %r10, %r10
    
.s_loop:
    cmp     %r10, %rdi
    jle     .s_loop_done
    
    # j = 0
    xor     %r14, %r14
    
.j_loop:
    cmp     %r14, %r12
    jle     .j_loop_done
    
    # tw_index = 2 * j * step (in doubles)
    mov     %r14, %rax
    imul    %r13, %rax
    shl     $4, %rax
    
    # Load twiddle factors
    movsd   (%rbx, %rax), %xmm0      # wr
    movsd   8(%rbx, %rax), %xmm1     # wi
    
    # Calculate pointers
    mov     %r10, %rax
    add     %r14, %rax     # s + j
    shl     $4, %rax
    lea     (%r8, %rax), %r15       # r15 = a
    
    # b = a + half * 16
    mov     %r12, %rax
    shl     $4, %rax
    lea     (%r15, %rax), %r9       # r9 = b
    
    # Load a[0], a[1]
    movsd   (%r15), %xmm2
    movsd   8(%r15), %xmm3
    
    # Load b[0], b[1]
    movsd   (%r9), %xmm4
    movsd   8(%r9), %xmm5
    
    # Compute tr = wr * b[0] - wi * b[1]
    movsd   %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    
    # Compute ti = wr * b[1] + wi * b[0]
    movsd   %xmm5, %xmm7
    mulsd   %xmm0, %xmm7
    movsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm7
    
    # b[0] = a[0] - tr
    movsd   %xmm2, %xmm9
    subsd   %xmm6, %xmm9
    movsd   %xmm9, (%r9)
    
    # b[1] = a[1] - ti
    movsd   %xmm3, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm9, 8(%r9)
    
    # a[0] = a[0] + tr
    addsd   %xmm6, %xmm2
    movsd   %xmm2, (%r15)
    
    # a[1] = a[1] + ti
    addsd   %xmm7, %xmm3
    movsd   %xmm3, 8(%r15)
    
    inc     %r14
    jmp     .j_loop
    
.j_loop_done:
    add     %r11, %r10
    jmp     .s_loop
    
.s_loop_done:
    shl     $1, %r11
    jmp     .len_loop
    
.len_loop_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
