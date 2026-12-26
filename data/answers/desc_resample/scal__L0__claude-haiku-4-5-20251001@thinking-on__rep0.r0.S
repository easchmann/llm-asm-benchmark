.globl scal
.align 8
scal:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (long) - number of elements
    # xmm0 = a (double) - scalar multiplier
    # rsi = x (double*) - pointer to array
    
    test    %rdi, %rdi      # n > 0?
    jle     .Lend           # if not, return
    
    xor     %rax, %rax      # i = 0
    
    cmp     $4, %rdi        # n < 4?
    jl      .Lscalar_loop   # if so, use scalar loop
    
    # Vectorized loop: process 4 elements per iteration
    mov     %rdi, %rcx
    shr     $2, %rcx        # rcx = n / 4
    
.Lavx2_loop:
    # Load 4 elements
    movsd   (%rsi,%rax,8), %xmm1       # x[i]
    movsd   8(%rsi,%rax,8), %xmm2      # x[i+1]
    movsd   16(%rsi,%rax,8), %xmm3     # x[i+2]
    movsd   24(%rsi,%rax,8), %xmm4     # x[i+3]
    
    # Multiply by scalar
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm4
    
    # Store 4 elements
    movsd   %xmm1, (%rsi,%rax,8)
    movsd   %xmm2, 8(%rsi,%rax,8)
    movsd   %xmm3, 16(%rsi,%rax,8)
    movsd   %xmm4, 24(%rsi,%rax,8)
    
    add     $4, %rax        # i += 4
    dec     %rcx            # decrement chunk counter
    jnz     .Lavx2_loop
    
    # Scalar loop: process remaining elements (0-3)
.Lscalar_loop:
    cmp     %rax, %rdi      # i >= n?
    jge     .Lend           # if so, return
    
    movsd   (%rsi,%rax,8), %xmm1  # x[i]
    mulsd   %xmm0, %xmm1          # x[i] *= a
    movsd   %xmm1, (%rsi,%rax,8)  # store x[i]
    
    inc     %rax                   # i++
    jmp     .Lscalar_loop
    
.Lend:
    ret
