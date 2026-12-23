    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    
    # Save non-volatile registers
    push    %rbx
    push    %r12
    push    %r13
    
    xor     %eax, %eax                  # s = 0
    
    # Handle n < 4 case directly (and any remainder after main loop)
    mov     %rdi, %rcx
    shr     $2, %rcx                    # number of full 4-element groups
    je      .Lhandle_remainder
    
    # Vectorized loop for 4 elements at a time
    xor     %r8, %r8                    # index = 0
    vpxor   %ymm0, %ymm0, %ymm0         # zero vector for running sum
    
.Lvector_loop:
    vmovdqu (%rsi, %r8, 8), %ymm1       # load 4 longs
    vpaddq  %ymm1, %ymm0, %ymm0         # accumulate vector sum
    vmovdqu %ymm0, (%rdx, %r8, 8)       # store 4 sums
    add     $4, %r8
    dec     %rcx
    jnz     .Lvector_loop
    
    # Extract the last vector sum to get the scalar running total
    vextracti128 $1, %ymm0, %xmm1       # upper 128 bits
    vpaddq  %xmm1, %xmm0, %xmm0         # combine pairs
    vmovq   %xmm0, %rax                 # low 64 bits
    vpextrq $1, %xmm0, %r10             # high 64 bits
    add     %r10, %rax                  # total scalar sum of all elements
    
    # Handle remainder (0 to 3 elements)
.Lhandle_remainder:
    mov     %r8, %rcx                   # current index
    mov     %rdi, %r9                   # n
    sub     %r8, %r9                    # remaining count
    je      .Ldone
    
    lea     (%rsi, %rcx, 8), %r10       # pointer to current a position
    lea     (%rdx, %rcx, 8), %r11       # pointer to current out position
    
.Lscalar_loop:
    mov     (%r10), %r12
    add     %r12, %rax
    mov     %rax, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lscalar_loop
    
.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    
    .size prefix_sum, .-prefix_sum
