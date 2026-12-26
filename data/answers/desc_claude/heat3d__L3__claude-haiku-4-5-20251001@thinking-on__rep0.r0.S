.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Compute n^2
    mov %r13, %rax
    imul %r13, %rax     # rax = n^2
    
    cmp $0, %r12
    jle .Ldone
    
.Ltstep_loop:
    # First half: B = f(A)
    mov %r14, %rsi      # rsi = source (A)
    mov %r15, %rdi      # rdi = dest (B)
    mov %rax, %r8       # r8 = n^2
    call .Lupdate_arrays
    
    # Second half: A = f(B)
    mov %r15, %rsi      # rsi = source (B)
    mov %r14, %rdi      # rdi = dest (A)
    mov %rax, %r8       # r8 = n^2
    call .Lupdate_arrays
    
    dec %r12
    jnz .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

# Helper function to update arrays
# rsi = source array pointer
# rdi = destination array pointer
# r13 = n
# r8 = n^2
.Lupdate_arrays:
    mov %r13, %rax
    sub $1, %rax        # rax = n-1
    
    mov $1, %r9         # r9 = i
    
.Lloop_i:
    cmp %rax, %r9
    jge .Lend_i
    
    mov $1, %r10        # r10 = j
    
.Lloop_j:
    cmp %rax, %r10
    jge .Lend_j
    
    # Compute base index for (i,j,0): (i*n + j)*n
    mov %r9, %rbx
    imul %r13, %rbx     # i*n
    add %r10, %rbx      # i*n + j
    imul %r13, %rbx     # (i*n + j)*n = base index
    
    mov $1, %rcx        # rcx = k
    
.Lloop_k:
    cmp %rax, %rcx
    jge .Lend_k
    
    # Index at (i,j,k) = rbx + rcx
    mov %rbx, %rdx
    add %rcx, %rdx      # rdx = index
    
    # Start accumulating sum of neighbors
    pxor %xmm0, %xmm0   # xmm0 = 0
    
    # Load A[i+1,j,k]
    mov %rbx, %r11
    add %r8, %r11
    add %rcx, %r11
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i-1,j,k]
    mov %rbx, %r11
    sub %r8, %r11
    add %rcx, %r11
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i,j+1,k]
    mov %rbx, %r11
    add %r13, %r11
    add %rcx, %r11
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i,j-1,k]
    mov %rbx, %r11
    sub %r13, %r11
    add %rcx, %r11
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i,j,k+1]
    mov %rdx, %r11
    add $1, %r11
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i,j,k-1]
    mov %rdx, %r11
    sub $1, %r11
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Now xmm0 = sum of 6 neighbors
    # Multiply by 0.125
    movsd .Lconst_0125(%rip), %xmm2
    mulsd %xmm2, %xmm0
    
    # Load A[i,j,k]
    movsd (%rsi,%rdx,8), %xmm1
    
    # Add 0.25 * A[i,j,k]
    movsd .Lconst_025(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Store result in dest[i,j,k]
    movsd %xmm0, (%rdi,%rdx,8)
    
    inc %rcx
    jmp .Lloop_k
    
.Lend_k:
    inc %r10
    jmp .Lloop_j
    
.Lend_j:
    inc %r9
    jmp .Lloop_i
    
.Lend_i:
    ret

.section .rodata
.Lconst_025:
    .double 0.25
.Lconst_0125:
    .double 0.125
