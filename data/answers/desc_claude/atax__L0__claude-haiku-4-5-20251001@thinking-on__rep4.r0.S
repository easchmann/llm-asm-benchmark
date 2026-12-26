.globl atax
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    pxor %xmm0, %xmm0       # xmm0 = 0.0
    
    # Initialize y[j] = 0.0 for j = 0..n-1
    xor %r10, %r10          # j = 0
.L_init_y:
    cmp %rsi, %r10          # j < n?
    jge .L_init_y_done
    movsd %xmm0, (%r8, %r10, 8)
    inc %r10
    jmp .L_init_y
    
.L_init_y_done:
    # Outer loop: for i = 0..m-1
    xor %r10, %r10          # i = 0
    
.L_outer:
    cmp %rdi, %r10          # i < m?
    jge .L_outer_done
    
    # Inner loop 1: tmp[i] = sum of A[i*n+j] * x[j]
    pxor %xmm1, %xmm1       # xmm1 accumulator = 0.0
    xor %r11, %r11          # j = 0
    
.L_inner1:
    cmp %rsi, %r11          # j < n?
    jge .L_inner1_done
    
    # Compute A[i*n+j] address
    mov %r10, %rax
    imul %rsi, %rax         # rax = i * n
    add %r11, %rax          # rax = i*n + j
    
    movsd (%rdx, %rax, 8), %xmm2   # xmm2 = A[i*n+j]
    movsd (%rcx, %r11, 8), %xmm3   # xmm3 = x[j]
    mulsd %xmm3, %xmm2             # xmm2 = A[i*n+j] * x[j]
    addsd %xmm2, %xmm1             # xmm1 += xmm2
    
    inc %r11
    jmp .L_inner1
    
.L_inner1_done:
    # Store tmp[i]
    movsd %xmm1, (%r9, %r10, 8)
    
    # Inner loop 2: y[j] += A[i*n+j] * tmp[i]
    xor %r11, %r11          # j = 0
    
.L_inner2:
    cmp %rsi, %r11          # j < n?
    jge .L_inner2_done
    
    # Compute A[i*n+j] address
    mov %r10, %rax
    imul %rsi, %rax         # rax = i * n
    add %r11, %rax          # rax = i*n + j
    
    movsd (%rdx, %rax, 8), %xmm2   # xmm2 = A[i*n+j]
    mulsd %xmm1, %xmm2             # xmm2 = tmp[i] * A[i*n+j]
    movsd (%r8, %r11, 8), %xmm3    # xmm3 = y[j]
    addsd %xmm2, %xmm3             # xmm3 = y[j] + xmm2
    movsd %xmm3, (%r8, %r11, 8)    # y[j] = xmm3
    
    inc %r11
    jmp .L_inner2
    
.L_inner2_done:
    inc %r10
    jmp .L_outer
    
.L_outer_done:
    ret
