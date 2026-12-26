.globl syrk
.text

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12        # n
    movq %rsi, %r13        # m
    movsd %xmm0, -8(%rbp)  # alpha
    movsd %xmm1, -16(%rbp) # beta
    movq %rdx, %r14        # C
    movq %rcx, %r15        # A
    
    # i loop
    xorq %r8, %r8          # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone
    
    # Compute base pointer for row i of C: C + i*n
    movq %r8, %rax
    imulq %r12, %rax       # i*n
    leaq (%r14,%rax,8), %r9  # r9 = &C[i*n]
    
    # Scale diagonal element C[i][i] by beta done first
    movsd (%r9), %xmm2
    mulsd -16(%rbp), %xmm2
    movsd %xmm2, (%r9)
    
    # j loop for j < i: scale C[i][j] and accumulate
    xorq %r10, %r10        # j = 0
.Lj_loop:
    cmpq %r8, %r10
    jge .Lk_loop_start     # if j >= i, go to k loop
    
    # Scale C[i][j]
    movsd (%r9,%r10,8), %xmm2
    mulsd -16(%rbp), %xmm2
    movsd %xmm2, (%r9,%r10,8)
    
    incq %r10
    jmp .Lj_loop
    
.Lk_loop_start:
    # k loop: for k = 0; k < m; k++
    xorq %r11, %r11        # k = 0
.Lk_loop:
    cmpq %r13, %r11
    jge .Lnext_i
    
    # Load alpha * A[i*m + k]
    movq %r13, %rax
    imulq %r8, %rax        # i*m
    addq %r11, %rax        # i*m + k
    leaq (%r15,%rax,8), %rbx  # &A[i*m + k]
    movsd (%rbx), %xmm2
    mulsd -8(%rbp), %xmm2   # alpha * A[i*m + k]
    
    # j loop: for j = 0; j <= i; j++
    xorq %r10, %r10        # j = 0
.Lj2:
    cmpq %r8, %r10
    jg .Lnext_k            # if j > i, exit j loop
    
    # C[i][j] += alpha * A[i*m+k] * A[j*m+k]
    movq %r13, %rax
    imulq %r10, %rax       # j*m
    addq %r11, %rax        # j*m + k
    leaq (%r15,%rax,8), %rbx  # &A[j*m + k]
    movsd (%rbx), %xmm3
    mulsd %xmm2, %xmm3     # term = alpha*A[i*m+k]*A[j*m+k]
    
    # Add to C[i][j]
    movsd (%r9,%r10,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r9,%r10,8)
    
    incq %r10
    jmp .Lj2
    
.Lnext_k:
    incq %r11
    jmp .Lk_loop
    
.Lnext_i:
    incq %r8
    jmp .Li_loop
    
.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
