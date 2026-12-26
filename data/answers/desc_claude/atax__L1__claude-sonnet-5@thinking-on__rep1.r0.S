/* call-id: 071963 */
.text
.globl atax
.type atax,@function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push %r12
    push %r13
    push %r14
    push %rbx

    # ---- zero y[0..n-1] ----
    pxor  %xmm0, %xmm0
    xorq  %r11, %r11
.Lzero_loop:
    cmpq  %rsi, %r11
    jge   .Lzero_done
    movsd %xmm0, (%r8,%r11,8)
    incq  %r11
    jmp   .Lzero_loop
.Lzero_done:

    xorq  %r12, %r12          # i = 0

.Louter:
    cmpq  %rdi, %r12
    jge   .Lend

    # row pointer = A + i*n*8
    movq  %r12, %rax
    imulq %rsi, %rax
    leaq  (%rdx,%rax,8), %r13 # r13 = row pointer

    # ---- tmp[i] = sum_j A[i][j] * x[j] ----
    pxor  %xmm1, %xmm1        # accumulator
    xorq  %r14, %r14          # j = 0
.Linner1:
    cmpq  %rsi, %r14
    jge   .Linner1_done
    movsd (%r13,%r14,8), %xmm2
    movsd (%rcx,%r14,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq  %r14
    jmp   .Linner1
.Linner1_done:
    movsd %xmm1, (%r9,%r12,8)   # tmp[i] = accumulator

    # ---- y[j] += A[i][j] * tmp[i] ----
    xorq  %r14, %r14          # j = 0
.Linner2:
    cmpq  %rsi, %r14
    jge   .Linner2_done
    movsd (%r13,%r14,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8,%r14,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%r14,8)
    incq  %r14
    jmp   .Linner2
.Linner2_done:

    incq  %r12
    jmp   .Louter

.Lend:
    pop  %rbx
    pop  %r14
    pop  %r13
    pop  %r12
    ret

.size atax,.-atax
