.globl trmv
.section .text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n
# rsi = L
# rdx = x
# rcx = y

trmv:
    # Handle edge case where n <= 0
    cmp $0, %rdi
    jle .done
    
    # Initialize outer loop counter i = 0
    xor %r8, %r8            # i = 0
    
.outer_loop:
    # Check if i < n
    cmp %rdi, %r8
    jge .done
    
    # Initialize y[i] = 0.0
    pxor %xmm0, %xmm0       # xmm0 = 0.0 (for accumulation)
    
    # Inner loop: j from 0 to i
    # Calculate number of iterations: j <= i means i+1 iterations
    lea 1(%r8), %r9         # r9 = i + 1 (number of elements to process)
    xor %r10, %r10          # j = 0
    
    # Check if we can use vectorized approach
    cmp $2, %r9
    jl .scalar_loop_start
    
.vector_loop:
    # Process 2 doubles at a time when possible
    cmp $2, %r9
    jl .scalar_finish
    
    # Calculate L[i*n + j]
    mov %r8, %r11
    imul %rdi, %r11         # r11 = i * n
    add %r10, %r11          # r11 = i*n + j
    
    # Load x[j] and x[j+1]
    vmovupd (%rdx, %r10, 8), %xmm1  # Load 2 doubles from x[j]
    
    # Load L[i*n + j] and L[i*n + j+1]
    vmovupd (%rsi, %r11, 8), %xmm2  # Load 2 doubles from L[i*n + j]
    
    # Multiply and accumulate
    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    add $2, %r10            # j += 2
    sub $2, %r9             # reduce remaining count
    jmp .vector_loop
    
.scalar_finish:
    # Horizontal add to get final result
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Check if there's one more element (odd case)
    cmp $0, %r9
    je .store_result
    
.scalar_loop_start:
    # Process remaining elements one by one
    cmp %r8, %r10
    jg .store_result
    
    # Calculate L[i*n + j]
    mov %r8, %r11
    imul %rdi, %r11         # r11 = i * n
    add %r10, %r11          # r11 = i*n + j
    
    # Load L[i*n + j] and x[j]
    vmovsd (%rsi, %r11, 8), %xmm1   # Load L[i*n + j]
    vmovsd (%rdx, %r10, 8), %xmm2   # Load x[j]
    
    # Multiply and accumulate
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r10                # j++
    jmp .scalar_loop_start
    
.store_result:
    # Store y[i] = accumulated sum
    mov %r8, %r11
    imul %rdi, %r11         # r11 = i * n (not really needed, but for clarity)
    # Actually we just need y[i], which is y + i*8
    vmovsd %xmm0, (%rcx, %r8, 8)
    
    # Move to next i
    inc %r8
    jmp .outer_loop
    
.done:
    ret
