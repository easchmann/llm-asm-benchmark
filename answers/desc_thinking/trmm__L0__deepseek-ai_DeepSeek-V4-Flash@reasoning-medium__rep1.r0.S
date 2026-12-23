/* trmm: triangular matrix multiply with unit lower triangular A */
.text
.globl trmm
trmm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Allocate local space to store alpha
    subq $8, %rsp
    vmovsd %xmm0, (%rsp)          # store alpha

    # Store arguments in callee-saved registers
    movq %rdi, %r12               # m
    movq %rsi, %r13               # n
    movq %rdx, %r14               # A
    movq %rcx, %r15               # B

    xorl %ebx, %ebx               # i = 0

.Louter_loop:
    cmpq %r12, %rbx               # if i >= m, done
    jge .Louter_done

    # rsi = &B[i][0]
    movq %r13, %rax
    imulq %rbx, %rax              # i*n
    shlq $3, %rax                 # *8
    addq %r15, %rax
    movq %rax, %rsi

    # k = i+1; if k >= m, skip inner loop
    movq %rbx, %r11
    incq %r11                     # k = i+1
    cmpq %r12, %r11
    jge .Lscale_i

    # rdi = &A[k][i]
    movq %r11, %rax
    imulq %r12, %rax              # k*m
    addq %rbx, %rax               # + i
    shlq $3, %rax
    addq %r14, %rax
    movq %rax, %rdi

    # r8 = &B[k][0]
    movq %r11, %rax
    imulq %r13, %rax              # k*n
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %r8

.Linner_k_loop:
    # scalar = *rdi
    vmovsd (%rdi), %xmm1
    vbroadcastsd %xmm1, %ymm2     # ymm2 = {scalar, scalar, scalar, scalar}

    # Vectorized update over n elements (4 at a time)
    movq %r13, %rax
    shrq $2, %rax                 # number of 4-element chunks
    xorl %r9d, %r9d               # element offset

    testq %rax, %rax
    jz .Ltail_start

.Lvec_loop:
    vmovupd (%rsi,%r9,8), %ymm0   # B_i[j..j+3]
    vmovupd (%r8,%r9,8), %ymm1    # B_k[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1    # scalar * B_k
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%r9,8)
    addq $4, %r9
    decq %rax
    jnz .Lvec_loop

.Ltail_start:
    movq %r13, %rax
    andq $3, %rax                 # remaining elements
    testq %rax, %rax
    jz .Lnext_k

.Ltail_loop:
    vmovsd (%rsi,%r9,8), %xmm0    # B_i[j]
    vmovsd (%r8,%r9,8), %xmm1     # B_k[j]
    vmulsd %xmm2, %xmm1, %xmm1    # scalar * B_k[j]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%r9,8)
    incq %r9
    decq %rax
    jnz .Ltail_loop

.Lnext_k:
    # Advance A pointer by m (one row)
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi

    # Advance B_k pointer by n (one row)
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8

    # k++
    incq %r11
    cmpq %r12, %r11
    jl .Linner_k_loop

.Lscale_i:
    # Scale row i of B by alpha
    vmovsd (%rsp), %xmm0          # load alpha
    vbroadcastsd %xmm0, %ymm2     # broadcast alpha

    movq %r13, %rax
    shrq $2, %rax
    xorl %r9d, %r9d
    testq %rax, %rax
    jz .Lscale_tail_start

.Lscale_vec:
    vmovupd (%rsi,%r9,8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r9,8)
    addq $4, %r9
    decq %rax
    jnz .Lscale_vec

.Lscale_tail_start:
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .Lnext_i

.Lscale_tail:
    vmovsd (%rsi,%r9,8), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r9,8)
    incq %r9
    decq %rax
    jnz .Lscale_tail

.Lnext_i:
    incq %rbx
    jmp .Louter_loop

.Louter_done:
    # Deallocate local space and restore registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
