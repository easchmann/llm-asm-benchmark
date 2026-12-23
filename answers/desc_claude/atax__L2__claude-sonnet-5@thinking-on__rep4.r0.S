# atax.S
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# y = A^T (A x)
#
# Arguments (SysV AMD64):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

    .globl atax
    .text
    .type atax, @function
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r10      # m
    mov  %rsi, %r11      # n
    mov  %rdx, %r12      # A
    mov  %rcx, %r13      # x
    mov  %r8,  %r14      # y
    mov  %r9,  %r15      # tmp

    # n4 = n & ~3  (largest multiple of 4 <= n)
    mov  %r11, %r9
    and  $-4, %r9

    # ---- zero y[0..n-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %rax, %rax
.zero_vec:
    cmp  %r9, %rax
    jge  .zero_tail
    vmovupd %ymm0, (%r14,%rax,8)
    add  $4, %rax
    jmp  .zero_vec
.zero_tail:
    cmp  %r11, %rax
    jge  .zero_done
    movsd %xmm0, (%r14,%rax,8)
    inc  %rax
    jmp  .zero_tail
.zero_done:

    xor  %rbx, %rbx       # i = 0
    mov  %r12, %rbp       # row pointer = A + i*n (starts at A)

.row_loop:
    cmp  %r10, %rbx
    jge  .row_done

    # ---- dot = sum_j A[row+j]*x[j]  (vectorized) ----
    vxorpd %ymm1, %ymm1, %ymm1
    xor  %rax, %rax
.dot_vec:
    cmp  %r9, %rax
    jge  .dot_tail_setup
    vmovupd (%rbp,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add  $4, %rax
    jmp  .dot_vec
.dot_tail_setup:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.dot_tail:
    cmp  %r11, %rax
    jge  .dot_done
    movsd (%rbp,%rax,8), %xmm5
    movsd (%r13,%rax,8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm0
    inc  %rax
    jmp  .dot_tail
.dot_done:
    movsd %xmm0, (%r15,%rbx,8)      # tmp[i] = dot
    vbroadcastsd %xmm0, %ymm7       # broadcast dot

    # ---- y[j] += dot * A[row+j]  (vectorized) ----
    xor  %rax, %rax
.upd_vec:
    cmp  %r9, %rax
    jge  .upd_tail
    vmovupd (%rbp,%rax,8), %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vmovupd (%r14,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    add  $4, %rax
    jmp  .upd_vec
.upd_tail:
    cmp  %r11, %rax
    jge  .upd_done
    movsd (%rbp,%rax,8), %xmm5
    mulsd %xmm0, %xmm5
    movsd (%r14,%rax,8), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r14,%rax,8)
    inc  %rax
    jmp  .upd_tail
.upd_done:
    inc  %rbx
    lea  (%rbp,%r11,8), %rbp        # advance row pointer by n doubles
    jmp  .row_loop
.row_done:

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size atax, .-atax
