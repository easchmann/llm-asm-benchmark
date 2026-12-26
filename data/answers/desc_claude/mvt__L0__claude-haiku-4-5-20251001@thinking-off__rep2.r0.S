.section .text
.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8 = y_2
# r9 = A

mvt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = x1
    mov %rdx, %r14          # r14 = x2
    mov %rcx, %r15          # r15 = y_1
    # r8 = y_2 (already in r8)
    # r9 = A (already in r9)
    
    cmp $0, %r12
    jle .end
    
    # First loop: x1[i] += sum_j(A[i*n+j] * y_1[j])
    xor %rax, %rax          # i = 0
    
.loop1_i:
    cmp %rax, %r12
    jle .loop2_start
    
    # Load x1[i]
    movsd (%r13, %rax, 8), %xmm0
    
    # Inner loop j
    xor %rbx, %rbx          # j = 0
    
.loop1_j:
    cmp %rbx, %r12
    jle .loop1_j_end
    
    # A[i*n+j] is at A + (i*n+j)*8
    mov %rax, %r10
    imul %r12, %r10         # r10 = i*n
    add %rbx, %r10          # r10 = i*n + j
    movsd (%r9, %r10, 8), %xmm1
    
    # y_1[j]
    movsd (%r15, %rbx, 8), %xmm2
    
    # xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rbx
    jmp .loop1_j
    
.loop1_j_end:
    # Store x1[i]
    movsd %xmm0, (%r13, %rax, 8)
    
    add $1, %rax
    jmp .loop1_i
    
.loop2_start:
    # Second loop: x2[i] += sum_j(A[j*n+i] * y_2[j])
    xor %rax, %rax          # i = 0
    
.loop2_i:
    cmp %rax, %r12
    jle .end
    
    # Load x2[i]
    movsd (%r14, %rax, 8), %xmm0
    
    # Inner loop j
    xor %rbx, %rbx          # j = 0
    
.loop2_j:
    cmp %rbx, %r12
    jle .loop2_j_end
    
    # A[j*n+i] is at A + (j*n+i)*8
    mov %rbx, %r10
    imul %r12, %r10         # r10 = j*n
    add %rax, %r10          # r10 = j*n + i
    movsd (%r9, %r10, 8), %xmm1
    
    # y_2[j]
    movsd (%r8, %rbx, 8), %xmm2
    
    # xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rbx
    jmp .loop2_j
    
.loop2_j_end:
    # Store x2[i]
    movsd %xmm0, (%r14, %rax, 8)
    
    add $1, %rax
    jmp .loop2_i
    
.end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
