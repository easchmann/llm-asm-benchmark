.text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 calling convention
# rdi = n, rsi = L, rdx = x, rcx = y
# Lower triangular matrix-vector multiplication: y = L*x
# Only elements with column <= row are used.

trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    movq %rsi, %r13          # L
    movq %rdx, %r14          # x
    movq %rcx, %r15          # y

    xorl %ebx, %ebx          # i = 0

    # step = n * 8  (to advance row_ptr after each row)
    movq %r12, %rbp
    shlq $3, %rbp

    movq %r13, %rdx          # row_ptr = L (start of row 0)

.loop_i:
    cmpq %r12, %rbx          # while (i < n)
    jae .end_loop_i

    # Compute i-3 in rax (signed) for vector loop condition
    movq %rbx, %rax
    subq $3, %rax

    # Zero vector accumulator (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0

    xorl %ecx, %ecx          # j = 0

    # Check if vector loop can run: j <= i-3
    cmpq %rax, %rcx
    jg  .vector_done

.vector_loop:
    # Load 4 elements from L[i][j] and x[j]
    vmovupd (%rdx, %rcx, 8), %ymm1    # L row
    vmovupd (%r14, %rcx, 8), %ymm2    # x

    # Accumulate: ymm0 += ymm1 * ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rcx                     # j += 4
    cmpq %rax, %rcx
    jle .vector_loop

.vector_done:
    # Reduce vector accumulator to scalar (sum in xmm0[0])
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.scalar_tail:
    cmpq %rbx, %rcx          # while (j <= i)
    jg  .scalar_done
    vmovsd (%rdx, %rcx, 8), %xmm1    # L[i][j]
    vmovsd (%r14, %rcx, 8), %xmm2    # x[j]
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rcx
    jmp .scalar_tail

.scalar_done:
    # Store result: y[i] = sum
    vmovsd %xmm0, (%r15, %rbx, 8)

    # Advance row_ptr to next row
    addq %rbp, %rdx
    incq %rbx                       # i++
    jmp .loop_i

.end_loop_i:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmv, .-trmv
