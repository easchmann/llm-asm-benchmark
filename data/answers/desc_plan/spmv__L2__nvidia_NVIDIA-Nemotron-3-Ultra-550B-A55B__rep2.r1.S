.section .text
.globl spmv
.type spmv, @function
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # nrows
    movq %rdx, %r13          # rowptr
    movq %rcx, %r14          # col
    movq %r8, %r15           # val
    movq %r9, %r10           # x
    movq 48(%rsp), %r11      # y (5 pushes * 8 = 40, + return addr 8 = 48)

    vpcmpeqq %ymm4, %ymm4, %ymm4   # all‑ones mask for vgatherqpd
    xorq %rbx, %rbx                  # i = 0

.outer_loop:
    cmpq %r12, %rbx
    jge .done

    movq (%r13,%rbx,8), %rax         # rowptr[i]
    movq 8(%r13,%rbx,8), %rcx        # rowptr[i+1]
    cmpq %rax, %rcx
    je .empty_row

    vxorpd %ymm0, %ymm0, %ymm0       # zero accumulator (4 doubles)
    movq %rax, %rdx                  # current nonzero index = start
    movq %rcx, %rsi
    subq %rax, %rsi                  # rsi = nnz (nonzeros in this row)
    movq %rsi, %r8
    andq $3, %r8                     # remainder = nnz % 4
    shrq $2, %rsi                    # rsi = nnz / 4 (vector iterations)
    testq %rsi, %rsi
    jz .remainder

.vector_loop:
    vmovupd (%r15,%rdx,8), %ymm1     # load 4 val elements
    vmovdqu (%r14,%rdx,8), %ymm2     # load 4 col indices (as 64‑bit integers)
    vpsllq $3, %ymm2, %ymm2          # scale indices by 8 (sizeof double)
    vgatherqpd (%r10,%ymm2), %ymm4, %ymm3  # gather x[col] with scale 1
    vmulpd %ymm3, %ymm1, %ymm1       # val * x
    vaddpd %ymm1, %ymm0, %ymm0       # accumulate
    addq $4, %rdx
    decq %rsi
    jnz .vector_loop

.remainder:
    testq %r8, %r8
    jz .horizontal_sum

.scalar_loop:
    movsd (%r15,%rdx,8), %xmm1       # val[rdx]
    movq (%r14,%rdx,8), %rcx         # col[rdx]
    movsd (%r10,%rcx,8), %xmm2       # x[col[rdx]]
    mulsd %xmm2, %xmm1               # val * x
    addsd %xmm1, %xmm0               # accumulate in low 64 bits of ymm0
    incq %rdx
    decq %r8
    jnz .scalar_loop

.horizontal_sum:
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = high 128 bits (lanes 2,3)
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0 = [sum, sum]
    movsd %xmm0, (%r11,%rbx,8)       # store y[i]
    jmp .next_row

.empty_row:
    movq $0, (%r11,%rbx,8)           # y[i] = 0.0

.next_row:
    incq %rbx
    jmp .outer_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
