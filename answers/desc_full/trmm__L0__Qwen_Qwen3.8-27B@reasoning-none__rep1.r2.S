# x86-64 Linux, System V calling convention
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    # Save xmm0 (alpha) on stack since we'll use xmm registers
    movaps  %xmm0, (%rsp)
    
    # rdi = m, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r15        # r15 = m
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r13        # r13 = A
    movq    %rcx, %r12        # r12 = B
    
    # Loop over i from 0 to m-1
    xorl    %edi, %edi        # i = 0
.Louter_loop:
    cmpq    %r15, %rdi
    jge     .Lend
    
    # i is in rdi
    # B_row_i = B + i * n * 8
    # A_col_i: for A[k*m + i], k from i+1 to m-1
    
    # Compute B + i*n
    movq    %r14, %rax
    imulq   %rdi, %rax
    leaq    (%r12, %rax, 8), %rbx   # rbx = B + i*n*8
    
    # Inner loop over j from 0 to n-1
    xorl    %esi, %esi        # j = 0
.Linner_loop:
    cmpq    %r14, %rsi
    jge     .Lnext_i
    
    # B[i*n + j] is at (%rbx, %rsi, 8)
    movsd   (%rbx, %rsi, 8), %xmm1  # load B[i*n + j]
    
    # Accumulate sum over k from i+1 to m-1
    # sum = 0
    xorps   %xmm2, %xmm2
    
    movq    %rdi, %r8         # k starts at i+1
    addq    $1, %r8           # k = i + 1
.Lk_loop:
    cmpq    %r15, %r8
    jge     .Lk_done
    
    # A[k*m + i] is at A + k*m*8 + i*8
    # B[k*n + j] is at B + k*n*8 + j*8
    
    # Compute offset for A: k*m + i, then *8
    movq    %r15, %rax
    imulq   %r8, %rax         # rax = k * m
    addq    %rdi, %rax        # rax = k*m + i
    leaq    (%r13, %rax, 8), %r9   # r9 = A + (k*m+i)*8
    
    # Compute offset for B: k*n + j, then *8
    movq    %r14, %rax
    imulq   %r8, %rax         # rax = k * n
    addq    %rsi, %rax        # rax = k*n + j
    leaq    (%r12, %rax, 8), %r10  # r10 = B + (k*n+j)*8
    
    movsd   (%r9), %xmm3       # A[k*m + i]
    movsd   (%r10), %xmm4      # B[k*n + j]
    mulsd   %xmm4, %xmm3       # xmm3 = A[k*m+i] * B[k*n+j]
    addsd   %xmm3, %xmm2       # sum += A[k*m+i] * B[k*n+j]
    
    addq    $1, %r8
    jmp     .Lk_loop
.Lk_done:
    # B[i*n + j] += sum
    addsd   %xmm2, %xmm1
    
    # B[i*n + j] = alpha * B[i*n + j]
    movaps  (%rsp), %xmm0
    mulsd   %xmm0, %xmm1       # xmm1 = alpha * B[i*n+j]
    
    movsd   %xmm1, (%rbx, %rsi, 8)
    
    addq    $1, %rsi
    jmp     .Linner_loop
    
.Lnext_i:
    addq    $1, %rdi
    jmp     .Louter_loop

.Lend:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
