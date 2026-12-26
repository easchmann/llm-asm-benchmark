/* FFT implementation in x86-64 assembly
 * void fft(long n, const double *tw, const double *x, double *y)
 * rdi = n, rsi = tw, rdx = x, rcx = y
 */

.globl fft
fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    
    # Handle base case: n == 1
    cmp     $1, %rdi
    je      .L_base_case
    
    # Save parameters
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = tw
    mov     %rdx, %r14          # r14 = x
    mov     %rcx, %r15          # r15 = y
    
    # Allocate space for even and odd sequences (2*n*8 bytes each = n*16 bytes each)
    mov     %r12, %rax
    shl     $4, %rax            # rax = n * 16 bytes
    sub     %rax, %rsp          # allocate even array
    sub     %rax, %rsp          # allocate odd array
    mov     %rsp, %rbx          # rbx = odd array (top of stack)
    add     %rax, %rbx          # rbx = even array (below odd)
    
    # Split x into even and odd indexed elements
    xor     %rcx, %rcx          # counter for x (j)
    xor     %r8, %r8            # counter for even
    xor     %r9, %r9            # counter for odd
    
.L_split_loop:
    cmp     %r12, %rcx
    jge     .L_split_done
    
    # Get element x[rcx]
    mov     %rcx, %rax
    shl     $3, %rax            # multiply by 8 (for doubles)
    movsd   (%r14, %rax), %xmm0 # real part
    movsd   8(%r14, %rax), %xmm1 # imag part
    
    # Check if even or odd index
    test    $1, %rcx
    je      .L_is_even
    
    # Odd index: store in odd array
    mov     %r9, %rax
    shl     $3, %rax
    movsd   %xmm0, (%rsp, %rax)
    movsd   %xmm1, 8(%rsp, %rax)
    inc     %r9
    jmp     .L_split_continue
    
.L_is_even:
    # Even index: store in even array
    mov     %r8, %rax
    shl     $3, %rax
    movsd   %xmm0, (%rbx, %rax)
    movsd   %xmm1, 8(%rbx, %rax)
    inc     %r8
    
.L_split_continue:
    inc     %rcx
    jmp     .L_split_loop
    
.L_split_done:
    mov     %r12, %rax
    shr     $1, %rax            # half_n = n/2
    
    # Allocate temporary arrays for results (2*half_n*8 bytes each)
    mov     %rax, %rcx
    shl     $4, %rcx            # half_n * 16
    sub     %rcx, %rsp          # allocate y_odd
    sub     %rcx, %rsp          # allocate y_even
    mov     %rsp, %r10          # r10 = y_even (top of stack)
    mov     %rsp, %r11
    add     %rcx, %r11          # r11 = y_odd (below y_even)
    
    # FFT(even)
    mov     %rax, %rdi          # n/2
    mov     %r13, %rsi          # tw
    mov     %rbx, %rdx          # even array
    mov     %r10, %rcx          # y_even
    call    fft
    
    # FFT(odd)
    mov     %rax, %rdi          # n/2
    mov     %r13, %rsi          # tw
    mov     %rsp, %rdx
    add     $32, %rdx           # point to odd array (skip y_even and y_odd temps)
    mov     %r11, %rcx          # y_odd
    call    fft
    
    # Combine results using twiddle factors
    mov     %rax, %rcx          # half_n
    xor     %r8, %r8            # k = 0
    
.L_combine_loop:
    cmp     %rcx, %r8
    jge     .L_combine_done
    
    # Get y_even[k]
    mov     %r8, %rax
    shl     $3, %rax
    movsd   (%r10, %rax), %xmm0 # y_even_real
    movsd   8(%r10, %rax), %xmm1 # y_even_imag
    
    # Get y_odd[k]
    movsd   (%r11, %rax), %xmm2 # y_odd_real
    movsd   8(%r11, %rax), %xmm3 # y_odd_imag
    
    # Get twiddle factor tw[k]
    movsd   (%r13, %rax), %xmm4 # tw_real
    movsd   8(%r13, %rax), %xmm5 # tw_imag
    
    # Multiply y_odd[k] by tw[k]
    # result = (a+bi)(c+di) = ac-bd + (ad+bc)i
    movsd   %xmm2, %xmm6        # copy y_odd_real
    mulsd   %xmm4, %xmm6        # y_odd_real * tw_real
    movsd   %xmm3, %xmm7        # copy y_odd_imag
    mulsd   %xmm5, %xmm7        # y_odd_imag * tw_imag
    subsd   %xmm7, %xmm6        # real part = ac - bd
    
    movsd   %xmm2, %xmm7        # copy y_odd_real
    mulsd   %xmm5, %xmm7        # y_odd_real * tw_imag
    movsd   %xmm3, %xmm8        # copy y_odd_imag
    mulsd   %xmm4, %xmm8        # y_odd_imag * tw_real
    addsd   %xmm8, %xmm7        # imag part = ad + bc
    
    # y[k] = y_even[k] + tw[k]*y_odd[k]
    movsd   %xmm0, %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm1, %xmm9
    addsd   %xmm7, %xmm9
    
    mov     %r8, %rax
    shl     $3, %rax
    movsd   %xmm8, (%r15, %rax)
    movsd   %xmm9, 8(%r15, %rax)
    
    # y[k+n/2] = y_even[k] - tw[k]*y_odd[k]
    movsd   %xmm0, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm1, %xmm9
    subsd   %xmm7, %xmm9
    
    mov     %r8, %rax
    add     %rcx, %rax
    shl     $3, %rax
    movsd   %xmm8, (%r15, %rax)
    movsd   %xmm9, 8(%r15, %rax)
    
    inc     %r8
    jmp     .L_combine_loop
    
.L_combine_done:
    # Clean up and return
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
.L_base_case:
    # For n=1, just copy x to y
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
