    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # align stack

    mov     %rdi, %r8         # n
    mov     %rsi, %r9         # data
    mov     %rdx, %r10        # nbins
    mov     %rcx, %r11        # hist

    # Initialize all histogram bins to zero
    xor     %eax, %eax
    mov     %r10, %rcx
    mov     %r11, %rdi
    rep stosq                  # zero nbins * 8 bytes

    # If n is small (less than 8), use scalar path
    cmp     $8, %r8
    jl      .L_scalar_loop

    # Vectorized loop using AVX2
    mov     %r8, %rax
    and     $-8, %rax         # process multiples of 8 elements
    xor     %ecx, %ecx        # index

.L_vector_loop:
    # Load 8 data values
    vmovdqu (%r9,%rcx,8), %ymm0
    
    # For each of the 8 values, increment corresponding histogram bin
    # We'll use a scalar approach per element for correctness
    vmovq   %xmm0, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vpextrq $1, %xmm0, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vpextrq $2, %xmm0, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vpextrq $3, %xmm0, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vpextrq $1, %xmm1, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vpextrq $2, %xmm1, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    vpextrq $3, %xmm1, %rsi
    mov     %rsi, %rbx
    incq    (%r11,%rbx,8)
    
    add     $8, %rcx
    cmp     %rax, %rcx
    jl      .L_vector_loop

    # Handle remaining elements
    mov     %r8, %rax
    and     $7, %rax          # remainder
    test    %rax, %rax
    jz      .L_done
    
    mov     %rax, %rcx
    # Skip already-processed elements
    mov     %r8, %rax
    and     $-8, %rax
    add     %rax, %rcx        # start index for remainder
    mov     %rcx, %rbx
    # Now rbx = current index

.L_scalar_remainder:
    mov     (%r9,%rbx,8), %rsi
    incq    (%r11,%rsi,8)
    inc     %rbx
    dec     %rax
    jnz     .L_scalar_remainder
    jmp     .L_done

.L_scalar_loop:
    xor     %ecx, %ecx
.L_scalar_iter:
    mov     (%r9,%rcx,8), %rsi
    incq    (%r11,%rsi,8)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .L_scalar_iter

.L_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size histogram, .-histogram
