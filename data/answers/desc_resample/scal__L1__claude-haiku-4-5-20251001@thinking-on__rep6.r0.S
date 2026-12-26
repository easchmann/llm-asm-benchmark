.text
.globl scal

scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jz .done
    
    xor %rax, %rax              # i = 0
    
.loop:
    mov %rdi, %rcx
    sub %rax, %rcx              # remaining = n - i
    
    cmp $4, %rcx
    jl .process_tail
    
    # Process 4 elements using AVX
    vmovupd (%rsi, %rax, 8), %ymm1
    vbroadcastsd %xmm0, %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    add $4, %rax
    jmp .loop
    
.process_tail:
    # Handle remaining 1-3 elements
    test %rcx, %rcx
    jz .done
    
    cmp $2, %rcx
    jge .process_2_or_3
    
    # Process 1 element
    vmovsd (%rsi, %rax, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi, %rax, 8)
    jmp .done
    
.process_2_or_3:
    # Process 2 elements
    vmovupd (%rsi, %rax, 8), %xmm1
    vbroadcastsd %xmm0, %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi, %rax, 8)
    
    cmp $3, %rcx
    jl .done
    
    # Process 3rd element if needed
    vmovsd 16(%rsi, %rax, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 16(%rsi, %rax, 8)
    
.done:
    ret
