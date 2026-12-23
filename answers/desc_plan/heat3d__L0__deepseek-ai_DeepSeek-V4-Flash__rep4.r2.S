    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r13          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %rbp          # A base
    movq %rcx, %r8           # B base

    # Compute loop bounds: n-2
    movq %r12, %r14          # n
    subq $2, %r14            # n-2 (interior bound)

    # Compute strides
    movq %r12, %rax
    shlq $3, %rax            # n*8 = stride_j
    movq %rax, %r10          # r10 = stride_j
    
    imulq %r12, %rax         # n*n*8
    movq %rax, %r11          # r11 = stride_i

    xorq %r15, %r15          # t counter
.Lt_loop:
    cmpq %r13, %r15
    jge .Lend

    # Phase 1: Compute B from A
    movq $1, %rbx            # i = 1
.Li1:
    cmpq %r14, %rbx
    jg .Lp1_done
    
    # Compute i*stride_i for this i
    movq %rbx, %rax
    imulq %r11, %rax         # i*stride_i
    movq %rax, %r9           # save i offset
    
    movq $1, %rcx            # j = 1
.Lj1:
    cmpq %r14, %rcx
    jg .Lnext_i1
    
    # Compute base offset: i*stride_i + j*stride_j
    movq %r9, %rax
    movq %rcx, %rdx
    imulq %r10, %rdx
    addq %rdx, %rax          # base offset bytes
    
    # Compute number of k values to process
    movq %r14, %rdi          # n-2
    movq $4, %rsi
    xorq %rdx, %rdx
    movq %rdi, %rax
    divq %rsi                # rax = floor((n-2)/4), rdx = remainder
    
    movq %rax, %rsi          # vector count
    testq %rsi, %rsi
    jz .Lk_scalar1
    movq $1, %rax            # k = 1
.Lk_vec1:
    cmpq %r14, %rax          # while k <= n-2 with vector (4 elements)
    jg .Lk_scalar1
    
    # Check if enough room for vector (k <= n-2-3 = n-5)
    movq %r14, %rdx
    subq $3, %rdx
    cmpq %rdx, %rax
    jg .Lk_scalar1

    # Vector pointers for A
    movq %rax, %rdx
    shlq $3, %rdx            # k*8
    addq %rax, %rdx          # (k+1)*8? no, this is wrong - need k*8 offset in row
    
    # Actually compute addresses directly using byte offsets
    movq %r9, %rdx           # i*stride_i
    movq %rcx, %rdi
    imulq %r10, %rdi
    addq %rdi, %rdx          # i*stride_i + j*stride_j
    
    movq %rbp, %rsi
    addq %rdx, %rsi          # source = A + offset
    movq %r8, %rdi
    addq %rdx, %rdi          # dest = B + offset
    
    # Load center A[k..k+3]
    movq %rax, %rdx
    shlq $3, %rdx            # k*8
    addq %rdx, %rsi          # points to A[i][j][k]
    addq %rdx, %rdi          # points to B[i][j][k]
    
    vmovupd (%rsi), %ymm7    # center = A[k..k+3]
    
    # Neighbor k+1
    vmovupd 8(%rsi), %ymm0
    # Neighbor k-1  
    vmovupd -8(%rsi), %ymm1
    # Neighbor i+1 (add stride_i)
    movq %r9, %rdx
    addq %r11, %rdx
    movq %rbp, %r8
    addq %rdx, %r8
    movq %rax, %rdx
    shlq $3, %rdx
    vmovupd (%r8,%rdx), %ymm2
    # Neighbor i-1
    movq %r9, %rdx
    subq %r11, %rdx
    movq %rbp, %r8
    addq %rdx, %r8
    movq %rax, %rdx
    shlq $3, %rdx
    vmovupd (%r8,%rdx), %ymm3
    # Neighbor j+1
    movq %r9, %rdx
    movq %rcx, %r8
    incq %r8
    imulq %r10, %r8
    addq %r8, %rdx
    movq %rbp, %r8
    addq %rdx, %r8
    movq %rax, %rdx
    shlq $3, %rdx
    vmovupd (%r8,%rdx), %ymm4
    # Neighbor j-1
    movq %r9, %rdx
    movq %rcx, %r8
    decq %r8
    imulq %r10, %r8
    addq %r8, %rdx
    movq %rbp, %r8
    addq %rdx, %r8
    movq %rax, %rdx
    shlq $3, %rdx
    vmovupd (%r8,%rdx), %ymm5

    # Compute: 0.125*(up - 2*center + down) + 0.125*(left - 2*center + right) + 0.125*(front - 2*center + back) + center
    # where up=i+1, down=i-1, left=j-1, right=j+1, front=k+1, back=k-1
    
    # ymm6 = 2*center
    vaddpd %ymm7, %ymm7, %ymm6
    
    # term1 = (i+1) - 2*center + (i-1)
    vsubpd %ymm6, %ymm2, %ymm0  # wait, need to restructure
    # Actually: term1 = ymm2 - ymm6 + ymm3
    vsubpd %ymm6, %ymm2, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vmulpd .LC1(%rip), %ymm0, %ymm0
    
    # term2 = (j+1) - 2*center + (j-1)
    vsubpd %ymm6, %ymm4, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd .LC1(%rip), %ymm1, %ymm1
    
    # term3 = (k+1) - 2*center + (k-1)
    vmovupd 8(%rsi), %ymm1    # k+1
    vmovupd -8(%rsi), %ymm2   # k-1
    vsubpd %ymm6, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmulpd .LC1(%rip), %ymm1, %ymm1
    
    # sum terms + center
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm7, %ymm0, %ymm0
    
    # Store to B
    vmovupd %ymm0, (%rdi)
    
    # Advance k by 4
    addq $4, %rax
    jmp .Lk_vec1

.Lk_scalar1:
    # Scalar loop for remaining k
    movq %rax, %rdx          # k = current value
.Lk_scalar_loop1:
    cmpq %r14, %rdx
    jg .Lk1_done
    
    # Compute addresses for this k
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9          # A[i][j][k]
    movsd (%r9), %xmm7      # center
    
    # i+1
    movq %rbx, %rdi
    incq %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    imulq %r12, %rdi
    addq %rdx, %rdi
    shlq $3, %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm0
    
    # i-1
    movq %rbx, %rdi
    decq %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    imulq %r12, %rdi
    addq %rdx, %rdi
    shlq $3, %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm1
    
    # compute i-term
    movsd %xmm7, %xmm6
    addsd %xmm6, %xmm6       # 2*center
    subsd %xmm6, %xmm0       # (i+1) - 2*center
    addsd %xmm1, %xmm0       # + (i-1)
    mulsd .LC1(%rip), %xmm0
    
    # j+1
    movq %rcx, %rdi
    incq %rdi
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9
    movsd (%r9), %xmm2
    
    # j-1
    movq %rcx, %rdi
    decq %rdi
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9
    movsd (%r9), %xmm3
    
    # compute j-term
    subsd %xmm6, %xmm2
    addsd %xmm3, %xmm2
    mulsd .LC1(%rip), %xmm2
    addsd %xmm2, %xmm0
    
    # k+1
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    leaq 8(,%rax,8), %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm4
    
    # k-1
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    leaq -8(,%rax,8), %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm5
    
    # compute k-term
    subsd %xmm6, %xmm4
    addsd %xmm5, %xmm4
    mulsd .LC1(%rip), %xmm4
    addsd %xmm4, %xmm0
    
    addsd %xmm7, %xmm0
    
    # store to B
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r8, %r9
    addq %rax, %r9
    movsd %xmm0, (%r9)
    
    incq %rdx
    jmp .Lk_scalar_loop1
.Lk1_done:
    incq %rcx
    jmp .Lj1
.Lnext_i1:
    incq %rbx
    jmp .Li1
.Lp1_done:

    # Phase 2: Compute A from B (swap roles)
    # Since we clobbered r8 earlier, restore base pointers
    movq %rbp, %rax          # temp
    movq %r8, %rbp           # rbp = B (source for phase 2)
    movq %rax, %r8           # r8 = A (dest for phase 2)

    movq $1, %rbx            # i = 1
.Li2:
    cmpq %r14, %rbx
    jg .Lp2_done
    
    movq %rbx, %rax
    imulq %r11, %rax
    movq %rax, %r9           # i offset
    
    movq $1, %rcx            # j = 1
.Lj2:
    cmpq %r14, %rcx
    jg .Lnext_i2
    
    movq %r9, %rax
    movq %rcx, %rdx
    imulq %r10, %rdx
    addq %rdx, %rax
    
    movq %rbp, %rsi
    addq %rax, %rsi          # source (B)
    movq %r8, %rdi
    addq %rax, %rdi          # dest (A)
    
    movq $1, %rax            # k
.Lk_scalar2:
    cmpq %r14, %rax
    jg .Lk2_done
    
    # compute addresses for B
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm7      # center from B
    
    # i+1
    movq %rbx, %rdi
    incq %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    imulq %r12, %rdi
    addq %rax, %rdi
    shlq $3, %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm0
    
    # i-1
    movq %rbx, %rdi
    decq %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    imulq %r12, %rdi
    addq %rax, %rdi
    shlq $3, %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm1
    
    # compute i-term
    movsd %xmm7, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm0
    addsd %xmm1, %xmm0
    mulsd .LC1(%rip), %xmm0
    
    # j+1
    movq %rcx, %rdi
    incq %rdi
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rdi, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm2
    
    # j-1
    movq %rcx, %rdi
    decq %rdi
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rdi, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm3
    
    # compute j-term
    subsd %xmm6, %xmm2
    addsd %xmm3, %xmm2
    mulsd .LC1(%rip), %xmm2
    addsd %xmm2, %xmm0
    
    # k+1
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    leaq 8(,%rdx,8), %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm4
    
    # k-1
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    leaq -8(,%rdx,8), %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm5
    
    # compute k-term
    subsd %xmm6, %xmm4
    addsd %xmm5, %xmm4
    mulsd .LC1(%rip), %xmm4
    addsd %xmm4, %xmm0
    
    addsd %xmm7, %xmm0
    
    # store to A
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %r8, %r9
    addq %rdx, %r9
    movsd %xmm0, (%r9)
    
    incq %rax
    jmp .Lk_scalar2
.Lk2_done:
    incq %rcx
    jmp .Lj2
.Lnext_i2:
    incq %rbx
    jmp .Li2
.Lp2_done:

    incq %r15
    jmp .Lt_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.LC1: .double 0.125
.LC1_end:
    .size heat3d, .LC1_end - heat3d
