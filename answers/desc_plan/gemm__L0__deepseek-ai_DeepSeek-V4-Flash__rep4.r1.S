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

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # r12 = ni (save before rdi is used as C pointer)
    movq %rsi, %rbx          # rbx = nj
    movq %rdx, %rbp          # rbp = nk

    # C, A, B pointers remain in rdi, rsi, r8

    xorq %r13, %r13          # i = 0

outer_i_loop:
    cmpq %r12, %r13          # if i >= ni, done
    jae done

    # Compute C_row = C + i*nj*8
    movq %r13, %rax          # rax = i
    imulq %rbx, %rax         # rax = i*nj
    leaq (%rdi,%rax,8), %r14 # r14 = C + i*nj*8

    # Compute A_row = A + i*nk*8
    movq %r13, %rax          # rax = i
    imulq %rbp, %rax         # rax = i*nk
    leaq (%rsi,%rax,8), %r15 # r15 = A + i*nk*8

    # Phase 1: Scale C row by beta
    xorq %rax, %rax          # j = 0
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta (broadcast)

scale_vector_loop:
    # while (j + 4 <= nj)
    movq %rbx, %rdx
    subq %rax, %rdx          # rdx = nj - j
    cmpq $4, %rdx
    jl  scale_scalar_loop

    vmovupd (%r14,%rax,8), %ymm2   # load 4 C values
    vmulpd %ymm3, %ymm2, %ymm2     # multiply by beta
    vmovupd %ymm2, (%r14,%rax,8)   # store back
    addq $4, %rax
    jmp scale_vector_loop

scale_scalar_loop:
    cmpq %rbx, %rax          # if j >= nj, done scaling
    jge scale_done
    movsd (%r14,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%rax,8)
    incq %rax
    jmp scale_scalar_loop

scale_done:
    # Phase 2: k loop
    xorq %rcx, %rcx          # k = 0

k_loop:
    cmpq %rbp, %rcx          # if k >= nk, next i
    jge next_i

    # t = alpha * A_row[k]
    movsd (%r15,%rcx,8), %xmm2   # load A_row[k]
    mulsd %xmm0, %xmm2           # t = alpha * A_row[k]

    # B_row = B + k*nj*8
    movq %rcx, %rax
    imulq %rbx, %rax         # rax = k*nj
    leaq (%r8,%rax,8), %r9   # r9 = B + k*nj*8

    # Inner j loop
    xorq %rax, %rax          # j = 0

inner_vector_loop:
    movq %rbx, %rdx
    subq %rax, %rdx          # rdx = nj - j
    cmpq $4, %rdx
    jl  inner_scalar_loop

    vbroadcastsd %xmm2, %ymm5   # ymm5 = t (broadcast)
    vmovupd (%r9,%rax,8), %ymm3 # load 4 B values
    vmulpd %ymm5, %ymm3, %ymm3  # t * B
    vmovupd (%r14,%rax,8), %ymm4 # load 4 C values
    vaddpd %ymm3, %ymm4, %ymm4  # C + t*B
    vmovupd %ymm4, (%r14,%rax,8) # store C
    addq $4, %rax
    jmp inner_vector_loop

inner_scalar_loop:
    cmpq %rbx, %rax          # if j >= nj
    jge inner_done
    movsd (%r14,%rax,8), %xmm3   # load C[j]
    movsd (%r9,%rax,8), %xmm4    # load B[j]
    mulsd %xmm2, %xmm4           # t * B[j]
    addsd %xmm4, %xmm3           # C[j] + t*B[j]
    movsd %xmm3, (%r14,%rax,8)
    incq %rax
    jmp inner_scalar_loop

inner_done:
    incq %rcx
    jmp k_loop

next_i:
    incq %r13
    jmp outer_i_loop

done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
