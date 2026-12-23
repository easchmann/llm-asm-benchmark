/* heat3d.S
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * SysV x86-64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .section .rodata
    .align 8
.LC_eighth:
    .double 0.125
.LC_quarter:
    .double 0.25

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # tsteps
    mov  %rsi, %r11        # n
    mov  %rdx, %r13        # A pointer
    mov  %rcx, %r14        # B pointer

    mov  %r11, %r8
    shl  $3, %r8           # r8 = n*8   (row stride in bytes)

    mov  %r11, %r9
    imul %r11, %r9         # r9 = n*n
    shl  $3, %r9           # r9 = n*n*8 (plane stride in bytes)

    lea  -1(%r11), %r10    # r10 = n-1  (loop bound: index must be < n-1)

    movsd .LC_eighth(%rip), %xmm14
    movsd .LC_quarter(%rip), %xmm15

    test %r12, %r12
    jle  .Lfunc_end

.Ltstep_loop:
    # ---------------- Block 1: src = A (r13), dst = B (r14) ----------------
    mov  $1, %rax
.L1_i:
    cmp  %r10, %rax
    jge  .L1_i_end
    mov  $1, %rbx
.L1_j:
    cmp  %r10, %rbx
    jge  .L1_j_end
    mov  $1, %rcx
.L1_k:
    cmp  %r10, %rcx
    jge  .L1_k_end

    mov  %rax, %rdx
    imul %r11, %rdx         # i*n
    add  %rbx, %rdx         # +j
    imul %r11, %rdx         # *n
    add  %rcx, %rdx         # +k   -> idx

    lea  (%r13,%rdx,8), %rsi   # p = src + idx*8
    lea  (%r14,%rdx,8), %rdi   # q = dst + idx*8

    movsd (%rsi), %xmm0        # center

    lea  (%rsi,%r9), %r15
    movsd (%r15), %xmm1        # src[i+1]
    mov  %rsi, %r15
    sub  %r9, %r15
    movsd (%r15), %xmm2        # src[i-1]
    addsd %xmm2, %xmm1         # sum_i

    lea  (%rsi,%r8), %r15
    movsd (%r15), %xmm3        # src[j+1]
    mov  %rsi, %r15
    sub  %r8, %r15
    movsd (%r15), %xmm4        # src[j-1]
    addsd %xmm4, %xmm3         # sum_j

    movsd 8(%rsi), %xmm5        # src[k+1]
    movsd -8(%rsi), %xmm6       # src[k-1]
    addsd %xmm6, %xmm5          # sum_k

    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1          # total neighbor sum

    mulsd %xmm14, %xmm1         # *0.125
    mulsd %xmm15, %xmm0         # center*0.25
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rdi)

    inc  %rcx
    jmp  .L1_k
.L1_k_end:
    inc  %rbx
    jmp  .L1_j
.L1_j_end:
    inc  %rax
    jmp  .L1_i
.L1_i_end:

    # ---------------- Block 2: src = B (r14), dst = A (r13) ----------------
    mov  $1, %rax
.L2_i:
    cmp  %r10, %rax
    jge  .L2_i_end
    mov  $1, %rbx
.L2_j:
    cmp  %r10, %rbx
    jge  .L2_j_end
    mov  $1, %rcx
.L2_k:
    cmp  %r10, %rcx
    jge  .L2_k_end

    mov  %rax, %rdx
    imul %r11, %rdx
    add  %rbx, %rdx
    imul %r11, %rdx
    add  %rcx, %rdx

    lea  (%r14,%rdx,8), %rsi   # p = src + idx*8  (src = B)
    lea  (%r13,%rdx,8), %rdi   # q = dst + idx*8  (dst = A)

    movsd (%rsi), %xmm0

    lea  (%rsi,%r9), %r15
    movsd (%r15), %xmm1
    mov  %rsi, %r15
    sub  %r9, %r15
    movsd (%r15), %xmm2
    addsd %xmm2, %xmm1

    lea  (%rsi,%r8), %r15
    movsd (%r15), %xmm3
    mov  %rsi, %r15
    sub  %r8, %r15
    movsd (%r15), %xmm4
    addsd %xmm4, %xmm3

    movsd 8(%rsi), %xmm5
    movsd -8(%rsi), %xmm6
    addsd %xmm6, %xmm5

    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1

    mulsd %xmm14, %xmm1
    mulsd %xmm15, %xmm0
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rdi)

    inc  %rcx
    jmp  .L2_k
.L2_k_end:
    inc  %rbx
    jmp  .L2_j
.L2_j_end:
    inc  %rax
    jmp  .L2_i
.L2_i_end:

    dec  %r12
    jnz  .Ltstep_loop

.Lfunc_end:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size heat3d, .-heat3d
