.globl atax
atax:
    push %rbx
    
    # Arguments:
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (pointer to m x n matrix, row-major)
    # rcx = x (pointer to n-element vector)
    # r8 = y (pointer to n-element output vector)
    # r9 = tmp (pointer to m-element scratch vector)
    
    # Initialize y to 0
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.zero_y:
    cmp %rax, %rsi
    jge .zero_y_done
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .zero_y
    
.zero_y_done:
    test %rdi, %rdi
    jz .done
    
    # Main loop: for each row i of A
    xor %r10, %r10        # i = 0
    
.for_i:
    cmp %r10, %rdi
    jge .done
    
    # Compute offset to start of row i (in elements)
    mov %r10, %r12
    imul %rsi, %r12       # r12 = i * n
    
    # Step 1: tmp[i] = dot product of A[i] and x
    xorpd %xmm0, %xmm0    # accumulator
    xor %r11, %r11        # j = 0
    
.dot_loop:
    cmp %r11, %rsi
    jge .dot_done
    
    # Element index: i*n + j
    mov %r12, %rax
    add %r11, %rax
    
    movsd (%rdx, %rax, 8), %xmm1    # A[i][j]
    movsd (%rcx, %r11, 8), %xmm2    # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .dot_loop
    
.dot_done:
    movsd %xmm0, (%r9, %r10, 8)     # tmp[i] = result
    
    # Step 2: y[j] += A[i][j] * tmp[i] for all j
    movsd (%r9, %r10, 8), %xmm2     # load tmp[i]
    vbroadcastsd %xmm2, %ymm2       # broadcast to ymm2
    
    xor %r11, %r11        # j = 0
    mov %rsi, %rbx
    shr $2, %rbx          # rbx = n / 4 (process 4 at a time)
    
.y_loop_vec:
    test %rbx, %rbx
    jz .y_loop_scalar
    
    # Compute offset for this group of 4
    mov %r12, %rax
    add %r11, %rax        # rax = i*n + j
    
    # Load 4 elements of A[i] row
    vmovupd (%rdx, %rax, 8), %ymm1
    # Load 4 elements of y
    vmovupd (%r8, %r11, 8), %ymm3
    
    # A[i][j..j+3] *= tmp[i]
    vmulpd %ymm2, %ymm1, %ymm1
    # y[j..j+3] += A[i][j..j+3] * tmp[i]
    vaddpd %ymm1, %ymm3, %ymm3
    
    vmovupd %ymm3, (%r8, %r11, 8)
    
    add $4, %r11
    dec %rbx
    jmp .y_loop_vec
    
.y_loop_scalar:
    # Handle remaining elements (n % 4)
    mov %rsi, %rbx
    and $3, %rbx
    
.y_scalar_loop:
    test %rbx, %rbx
    jz .y_done
    
    # Element index: i*n + j
    mov %r12, %rax
    add %r11, %rax
    
    movsd (%rdx, %rax, 8), %xmm1    # A[i][j]
    movsd (%r8, %r11, 8), %xmm3     # y[j]
    mulsd %xmm2, %xmm1              # A[i][j] *= tmp[i]
    addsd %xmm3, %xmm1              # += y[j]
    movsd %xmm1, (%r8, %r11, 8)     # y[j] = result
    
    inc %r11
    dec %rbx
    jmp .y_scalar_loop
    
.y_done:
    inc %r10
    jmp .for_i
    
.done:
    pop %rbx
    ret
