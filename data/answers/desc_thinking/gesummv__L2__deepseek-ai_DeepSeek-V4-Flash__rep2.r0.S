.globl gesummv
.text

# void gesummv(long n, double alpha, double beta, 
#              const double *A, const double *B, 
#              double *tmp, const double *x, double *y)
#
# rdi = n, rsi = alpha (xmm0), rdx = beta (xmm1), 
# rcx = A, r8 = B, r9 = tmp, 
# Stack: rsp+8 = x, rsp+16 = y

gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # align stack to 16

    # Load alpha and beta into registers
    vmovsd  %xmm0, -8(%rbp)     # Save alpha on stack
    vmovsd  %xmm1, -16(%rbp)    # Save beta on stack

    # Load x and y from stack
    mov     16(%rbp), %r10      # x = r10
    mov     24(%rbp), %r11      # y = r11

    # Set up loop variables
    mov     %rdi, %rax          # rax = n (rows/cols)
    
    # Zero out tmp array first
    xor     %r12, %r12          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rax, %r13          # n
    mov     %r9, %r14           # tmp pointer
    
.Lzero_tmp:
    cmp     %r13, %r12
    jge     .Lzero_done
    vmovupd %ymm0, (%r14,%r12,8)
    add     $4, %r12
    jmp     .Lzero_tmp
.Lzero_done:

    # Main loop over rows i = 0 to n-1
    xor     %r12, %r12          # i = 0
    
.Lrow_loop:
    cmp     %rax, %r12
    jge     .Lrow_done
    
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1    # accumulator for tmp[i]
    xor     %r13, %r13             # j = 0
    
    # base address for A row i: rcx + i*n*8
    imul    %rax, %r14, %r15       # r15 = n * i
    lea     (%rcx,%r15,8), %rbx    # A row base
    lea     (%r10,%r13,8), %r14    # x + j (will update)
    
.Linner_A:
    cmp     %rax, %r13
    jge     .Linner_A_done
    vmovupd (%rbx,%r13,8), %ymm2   # A[i][j..j+3]
    vmovupd (%r10,%r13,8), %ymm3   # x[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    add     $4, %r13
    jmp     .Linner_A
.Linner_A_done:
    
    # Reduce ymm1 to scalar tmp[i]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vpermilpd $0x1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vzeroupper
    
    # Store tmp[i]
    vmovsd  %xmm1, (%r9,%r12,8)

    # Compute y[i] = alpha*tmp[i] + beta * sum_j B[i][j]*x[j]
    vmovsd  -8(%rbp), %xmm0     # alpha
    vmulsd  %xmm1, %xmm0, %xmm0 # alpha * tmp[i]
    
    # Compute sum_j B[i][j]*x[j] with AVX
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %r13, %r13          # j = 0
    imul    %rax, %r14, %r15    # r15 = n*i
    lea     (%r8,%r15,8), %rbx  # B row base
    
.Linner_B:
    cmp     %rax, %r13
    jge     .Linner_B_done
    vmovupd (%rbx,%r13,8), %ymm2   # B[i][j..j+3]
    vmovupd (%r10,%r13,8), %ymm3   # x[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    add     $4, %r13
    jmp     .Linner_B
.Linner_B_done:
    
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vpermilpd $0x1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vzeroupper
    
    vmovsd  -16(%rbp), %xmm2    # beta
    vmulsd  %xmm1, %xmm2, %xmm2 # beta * (Bx)[i]
    vaddsd  %xmm2, %xmm0, %xmm0 # y[i] = alpha*tmp[i] + beta*sum
    
    vmovsd  %xmm0, (%r11,%r12,8)  # store y[i]
    
    inc     %r12
    jmp     .Lrow_loop
.Lrow_done:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
