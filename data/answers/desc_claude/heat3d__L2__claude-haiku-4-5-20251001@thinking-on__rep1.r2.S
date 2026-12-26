.section .rodata
const_two:    .double 2.0
const_eighth: .double 0.125

.text
.globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12             # r12 = tsteps
    movq %rsi, %r13             # r13 = n
    movq %rdx, %r14             # r14 = A
    movq %rcx, %r15             # r15 = B
    
    # Compute n*n*8 (byte stride for i-direction)
    movq %r13, %rbx
    imulq %r13, %rbx            # rbx = n*n
    shlq $3, %rbx               # rbx = n*n*8
    
    # Compute n*8 (byte stride for j-direction)
    movq %r13, %r8
    shlq $3, %r8                # r8 = n*8
    
    # Compute n-1 (upper bound for loops)
    leaq -1(%r13), %r9
    
    # Load constants
    movsd const_two(%rip), %xmm14
    movsd const_eighth(%rip), %xmm15
    
    xorq %r10, %r10             # step counter = 0
    
.Lsteps:
    cmpq %r12, %r10
    jge .Ldone
    
    # First update: B = A + 0.125 * Laplacian(A)
    movq $1, %rcx               # i = 1
.Li_first:
    cmpq %r9, %rcx
    jge .Li_first_done
    
    movq $1, %rdx               # j = 1
.Lj_first:
    cmpq %r9, %rdx
    jge .Lj_first_done
    
    movq $1, %rsi               # k = 1
.Lk_first:
    cmpq %r9, %rsi
    jge .Lk_first_done
    
    # Compute linear index: idx = (i*n + j)*n + k
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    
    # Base address of A[i,j,k]
    leaq (%r14, %rax, 8), %rdi
    
    # Load A[i,j,k]
    movsd (%rdi), %xmm0
    
    # Compute D_i = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]
    leaq (%rdi, %rbx), %r11
    movsd (%r11), %xmm1
    movq %rdi, %r11
    subq %rbx, %r11
    movsd (%r11), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    subsd %xmm2, %xmm1
    
    # Compute D_j = A[i,j+1,k] + A[i,j-1,k] - 2*A[i,j,k]
    leaq (%rdi, %r8), %r11
    movsd (%r11), %xmm2
    movq %rdi, %r11
    subq %r8, %r11
    movsd (%r11), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm14, %xmm3
    subsd %xmm3, %xmm2
    
    # Compute D_k = A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k]
    movsd 8(%rdi), %xmm3
    movsd -8(%rdi), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm14, %xmm4
    subsd %xmm4, %xmm3
    
    # Sum all Laplacian components
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    
    # Write to B[i,j,k]
    leaq (%r15, %rax, 8), %rdi
    movsd %xmm1, (%rdi)
    
    incq %rsi
    jmp .Lk_first
    
.Lk_first_done:
    incq %rdx
    jmp .Lj_first
    
.Lj_first_done:
    incq %rcx
    jmp .Li_first
    
.Li_first_done:
    # Second update: A = B + 0.125 * Laplacian(B)
    movq $1, %rcx               # i = 1
.Li_second:
    cmpq %r9, %rcx
    jge .Ldone_step
    
    movq $1, %rdx               # j = 1
.Lj_second:
    cmpq %r9, %rdx
    jge .Lj_second_done
    
    movq $1, %rsi               # k = 1
.Lk_second:
    cmpq %r9, %rsi
    jge .Lk_second_done
    
    # Compute linear index: idx = (i*n + j)*n + k
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    
    # Base address of B[i,j,k]
    leaq (%r15, %rax, 8), %rdi
    
    # Load B[i,j,k]
    movsd (%rdi), %xmm0
    
    # Compute D_i = B[i+1,j,k] + B[i-1,j,k] - 2*B[i,j,k]
    leaq (%rdi, %rbx), %r11
    movsd (%r11), %xmm1
    movq %rdi, %r11
    subq %rbx, %r11
    movsd (%r11), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    subsd %xmm2, %xmm1
    
    # Compute D_j = B[i,j+1,k] + B[i,j-1,k] - 2*B[i,j,k]
    leaq (%rdi, %r8), %r11
    movsd (%r11), %xmm2
    movq %rdi, %r11
    subq %r8, %r11
    movsd (%r11), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm14, %xmm3
    subsd %xmm3, %xmm2
    
    # Compute D_k = B[i,j,k+1] + B[i,j,k-1] - 2*B[i,j,k]
    movsd 8(%rdi), %xmm3
    movsd -8(%rdi), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm14, %xmm4
    subsd %xmm4, %xmm3
    
    # Sum all Laplacian components
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # A[i,j,k] = B[i,j,k] + 0.125 * (D_i + D_j + D_k)
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    
    # Write to A[i,j,k]
    leaq (%r14, %rax, 8), %rdi
    movsd %xmm1, (%rdi)
    
    incq %rsi
    jmp .Lk_second
    
.Lk_second_done:
    incq %rdx
    jmp .Lj_second
    
.Lj_second_done:
    incq %rcx
    jmp .Li_second
    
.Ldone_step:
    incq %r10
    jmp .Lsteps
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
