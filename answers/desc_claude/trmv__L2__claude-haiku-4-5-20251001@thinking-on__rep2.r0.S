.section .text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n
    # rsi = L (pointer)
    # rdx = x (pointer)
    # rcx = y (pointer)
    
    xor %r8, %r8        # i = 0

.outer_loop:
    cmp %rdi, %r8
    jge .done
    
    xorpd %xmm0, %xmm0  # accumulator = 0.0
    xor %r9, %r9        # j = 0
    
.inner_loop:
    cmp %r9, %r8        # if j > i, exit
    jl .inner_end
    
    # Compute offset for L[i][j] where L[i][j] is at (i*n + j)*8
    mov %r8, %rax
    imul %rdi, %rax     # rax = i*n
    add %r9, %rax       # rax = i*n + j
    shl $3, %rax        # rax = (i*n + j)*8
    movsd (%rsi, %rax), %xmm1   # xmm1 = L[i][j]
    
    # Load x[j]
    mov %r9, %rax
    shl $3, %rax        # rax = j*8
    movsd (%rdx, %rax), %xmm2   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .inner_loop
    
.inner_end:
    # Store y[i]
    mov %r8, %rax
    shl $3, %rax        # rax = i*8
    movsd %xmm0, (%rcx, %rax)   # y[i] = accumulator
    
    inc %r8
    jmp .outer_loop
    
.done:
    ret
