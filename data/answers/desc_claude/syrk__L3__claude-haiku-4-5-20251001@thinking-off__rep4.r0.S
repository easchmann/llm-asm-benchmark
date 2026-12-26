.section .text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n
# rsi = m
# rdx = alpha (as double in xmm0)
# rcx = beta (as double in xmm1)
# r8 = C
# r9 = A

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = m
    movsd %xmm0, -8(%rsp)    # save alpha on stack
    sub $8, %rsp
    movsd %xmm1, -8(%rsp)    # save beta on stack
    sub $8, %rsp
    mov %r8, %r14            # r14 = C
    mov %r9, %r15            # r15 = A
    
    xor %r10, %r10           # r10 = i (row counter)

.loop_i:
    cmp %r12, %r10           # if i >= n, done
    jge .done
    
    xor %r11, %r11           # r11 = j (column counter)

.loop_j:
    cmp %r10, %r11           # if j > i, skip to next i
    jg .next_i
    
    # Compute dot product of A[i,:] with A[j,:]
    # We need to compute sum of A[i,k] * A[j,k] for k = 0 to m-1
    
    xorpd %xmm2, %xmm2       # xmm2 accumulator for dot product
    xor %rbx, %rbx           # rbx = k (inner loop)
    
.loop_k:
    cmp %r13, %rbx           # if k >= m, done with dot product
    jge .dot_done
    
    # Load A[i,k]
    mov %r10, %rax
    imul %r13, %rax          # rax = i * m
    add %rbx, %rax           # rax = i * m + k
    movsd (%r15,%rax,8), %xmm3
    
    # Load A[j,k]
    mov %r11, %rax
    imul %r13, %rax          # rax = j * m
    add %rbx, %rax           # rax = j * m + k
    movsd (%r15,%rax,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rbx
    jmp .loop_k

.dot_done:
    # Now xmm2 has alpha * A[i,:] * A[j,:]^T
    # Load alpha and multiply
    movsd -16(%rsp), %xmm3   # xmm3 = alpha
    mulsd %xmm3, %xmm2
    
    # Load C[i,j], multiply by beta, and add
    mov %r10, %rax
    imul %r12, %rax          # rax = i * n
    add %r11, %rax           # rax = i * n + j
    movsd (%r14,%rax,8), %xmm3
    
    movsd -8(%rsp), %xmm4    # xmm4 = beta
    mulsd %xmm4, %xmm3
    
    addsd %xmm3, %xmm2
    
    # Store result back to C[i,j]
    movsd %xmm2, (%r14,%rax,8)
    
    inc %r11
    jmp .loop_j

.next_i:
    inc %r10
    jmp .loop_i

.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
