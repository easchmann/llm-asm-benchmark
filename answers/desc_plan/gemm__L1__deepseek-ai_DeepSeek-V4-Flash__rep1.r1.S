.globl gemm
.text

gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store arguments in callee-saved registers
    movq %rdi, %r13          # ni
    movq %rsi, %r14          # nj
    movq %rdx, %r15          # nk
    
    # Preserve pointers
    movq %rcx, %rbx          # C
    movq %r8, %rbp           # A
    movq %r9, %r12           # B
    
    # Move alpha and beta to scratch xmm regs
    vmovapd %xmm0, %xmm2     # alpha
    vmovapd %xmm1, %xmm3     # beta
    
    # Compute row strides in bytes
    movq %r14, %rax          # nj
    shlq $3, %rax            # *8
    movq %rax, %r10          # r10 = nj*8 = C row stride = B row stride
    
    movq %r15, %rax          # nk
    shlq $3, %rax            # *8
    movq %rax, %r11          # r11 = nk*8 = A row stride
    
    # Outer loop over i (0..ni-1)
    xorq %rcx, %rcx          # i = 0 (use rcx as i counter)
.Li_loop:
    cmpq %r13, %rcx
    jge .Ldone_i
    
    # Compute C row pointer
    movq %rbx, %rax          # base C
    movq %rcx, %r8           # copy i
    imulq %r10, %r8          # i * C_row_stride
    addq %r8, %rax           # C + i*C_row_stride
    movq %rax, %r8           # r8 = C_row
    
    # Compute A row pointer
    movq %rbp, %rax          # base A
    movq %rcx, %r9           # copy i
    imulq %r11, %r9          # i * A_row_stride
    addq %r9, %rax           # A + i*A_row_stride
    movq %rax, %r9           # r9 = A_row
    
    # Phase 1: beta * C[i][j] for all j
    xorq %rdx, %rdx          # j = 0
    
.Lbeta_vec_loop:
    leaq -4(%r14), %rax
    cmpq %rax, %rdx
    jg .Lbeta_tail_loop      # if j > nj-4, go to tail
    
    vbroadcastsd %xmm3, %ymm0   # beta in all lanes
    vmovupd (%r8,%rdx,8), %ymm1 # load 4 C values
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rdx,8) # store back
    addq $4, %rdx
    jmp .Lbeta_vec_loop

.Lbeta_tail_loop:
    cmpq %r14, %rdx
    jge .Lbeta_done
    
    movsd (%r8,%rdx,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    incq %rdx
    jmp .Lbeta_tail_loop

.Lbeta_done:
    # Phase 2: for each k
    xorq %rsi, %rsi          # k = 0
    
.Lk_loop:
    cmpq %r15, %rsi          # compare k with nk
    jge .Ldone_k
    
    # compute a_val = alpha * A_row[k]
    movsd (%r9,%rsi,8), %xmm0
    mulsd %xmm2, %xmm0       # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm6 # broadcast a_val
    
    # B row pointer
    movq %r12, %rax          # base B
    movq %rsi, %rdi          # copy k
    imulq %r10, %rdi         # k * B_row_stride
    addq %rdi, %rax          # B + k*B_row_stride
    movq %rax, %r10          # save B_row in r10 (reuse stride reg since no longer needed)
    
    # Inner loop over j, vectorised
    xorq %rdx, %rdx          # j = 0
    
.Lj_vec_loop:
    leaq -4(%r14), %rdi
    cmpq %rdi, %rdx
    jg .Lj_tail_loop         # if j > nj-4, go tail
    
    vmovupd (%r8,%rdx,8), %ymm4      # C[i][j..j+3]
    vmovupd (%r10,%rdx,8), %ymm5     # B[k][j..j+3]
    vfmadd231pd %ymm6, %ymm5, %ymm4  # C += alpha*A[i][k] * B[k][j]
    vmovupd %ymm4, (%r8,%rdx,8)      # store back
    addq $4, %rdx
    jmp .Lj_vec_loop

.Lj_tail_loop:
    cmpq %r14, %rdx
    jge .Ldone_j
    
    movsd (%r8,%rdx,8), %xmm4        # C[i][j]
    movsd (%r10,%rdx,8), %xmm5       # B[k][j]
    mulsd %xmm0, %xmm5               # alpha*A[i][k]*B[k][j]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r8,%rdx,8)
    incq %rdx
    jmp .Lj_tail_loop

.Ldone_j:
    incq %rsi                     # k++
    jmp .Lk_loop

.Ldone_k:
    # Restore B row stride to r10
    movq %r14, %r10
    shlq $3, %r10
    incq %rcx                     # i++
    jmp .Li_loop

.Ldone_i:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
