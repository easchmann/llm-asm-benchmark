    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Prologue (no need to save registers or stack)
    
    # Move n to rcx (loop counter)
    mov     %rdi, %rcx
    
    # Check if we can do 4 at a time
    mov     %rcx, %rax
    shr     $2, %rax            # rax = n / 4
    je      .scalar_loop        # if < 4 elements, go scalar
    
    # Broadcast scalar a into ymm register
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}
    
.vector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1       # ymm1 = x[0..3]
    vmovupd (%rdx), %ymm2       # ymm2 = y[0..3]
    
    # y = y + a*x
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx)
    
    # Advance pointers
    add     $32, %rsi           # 4 doubles * 8 bytes
    add     $32, %rdx
    dec     %rax
    jnz     .vector_loop
    
    # Handle remaining elements (0-3)
    and     $3, %ecx            # rcx = n % 4
    jz      .done
    
.scalar_loop:
    # Scalar: process one element at a time
    movsd   (%rsi), %xmm1       # x[i]
    movsd   (%rdx), %xmm2       # y[i]
    mulsd   %xmm0, %xmm1        # a * x[i]
    addsd   %xmm1, %xmm2        # y[i] + a*x[i]
    movsd   %xmm2, (%rdx)
    
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .scalar_loop
    
.done:
    vzeroupper                  # clear upper YMM bits (good practice)
    ret
.size axpy, .-axpy
