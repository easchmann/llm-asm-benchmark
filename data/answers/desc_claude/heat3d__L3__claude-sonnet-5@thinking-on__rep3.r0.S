# heat3d.S
# void heat3d(long tsteps, long n, double *A, double *B)
#
# AT&T syntax, x86-64 SysV ABI.
# A,B are n x n x n arrays, element (i,j,k) at ((i*n+j)*n+k).
# Only interior points (1<=i,j,k<=n-2) are updated; boundary stays fixed.
#
# Register plan (all permanent for the duration of the sweep macro):
#   %r8  = strideI  = n*n*8   (byte stride for i +1)
#   %r9  = -strideI           (byte stride for i -1, as a positive-add offset)
#   %r10 = strideJ  = n*8     (byte stride for j +1)
#   %r11 = -strideJ           (byte stride for j -1)
#   %rax = bound = n-2        (number of interior indices along any axis)
#   %rcx = t_cnt (tsteps countdown)
#
# Inside a sweep:
#   %r12 = base_i_src (ptr to (i,0,0) in src)
#   %r13 = base_i_dst (ptr to (i,0,0) in dst)
#   %r14 = i_cnt
#   %r15 = base_j_src (ptr to (i,j,0) in src)
#   %rbx = base_j_dst (ptr to (i,j,0) in dst)
#   %rbp = j_cnt
#   %rsi = p   (ptr to (i,j,k) in src)
#   %rdx = dst_p (ptr to (i,j,k) in dst)
#   %rdi = k_cnt
#
# A and B pointers are kept on the stack (not in registers) and are loaded
# directly into %r12/%r13 at the start of each sweep.

.section .rodata
.align 8
SIX:    .double 6.0
EIGHTH: .double 0.125

.text
.globl heat3d
.type heat3d, @function

.macro SWEEP src_off, dst_off
    mov \src_off(%rsp), %r12
    add %r8, %r12
    mov \dst_off(%rsp), %r13
    add %r8, %r13

    mov %rax, %r14
i_loop_\@:
    mov %r12, %r15
    add %r10, %r15
    mov %r13, %rbx
    add %r10, %rbx

    mov %rax, %rbp
j_loop_\@:
    mov %r15, %rsi
    add $8, %rsi
    mov %rbx, %rdx
    add $8, %rdx

    mov %rax, %rdi
k_loop_\@:
    movsd (%rsi), %xmm0          # val
    movsd -8(%rsi), %xmm1        # k-1
    addsd 8(%rsi), %xmm1         # + k+1
    movsd (%rsi,%r8,1), %xmm2    # i+1
    addsd %xmm2, %xmm1
    movsd (%rsi,%r9,1), %xmm2    # i-1
    addsd %xmm2, %xmm1
    movsd (%rsi,%r10,1), %xmm2   # j+1
    addsd %xmm2, %xmm1
    movsd (%rsi,%r11,1), %xmm2   # j-1
    addsd %xmm2, %xmm1
    # xmm1 = sum of six neighbors
    movsd %xmm0, %xmm2
    mulsd SIX(%rip), %xmm2       # 6*val
    subsd %xmm2, %xmm1           # sum - 6*val
    mulsd EIGHTH(%rip), %xmm1    # 0.125*(sum-6*val)
    addsd %xmm1, %xmm0           # val + ...
    movsd %xmm0, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz k_loop_\@

    add %r10, %r15
    add %r10, %rbx
    dec %rbp
    jnz j_loop_\@

    add %r8, %r12
    add %r8, %r13
    dec %r14
    jnz i_loop_\@
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    # save A, B pointers on stack
    mov %rdx, (%rsp)       # A
    mov %rcx, 8(%rsp)      # B

    # bound = n - 2
    mov %rsi, %rax
    sub $2, %rax

    # strideJ = n*8
    mov %rsi, %r10
    shl $3, %r10

    # strideI = strideJ * n
    mov %r10, %r8
    imul %rsi, %r8

    # negStrideI
    mov %r8, %r9
    neg %r9

    # negStrideJ
    mov %r10, %r11
    neg %r11

    # t_cnt = tsteps
    mov %rdi, %rcx

t_loop:
    test %rcx, %rcx
    jz t_done
    SWEEP 0, 8      # A -> B
    SWEEP 8, 0      # B -> A
    dec %rcx
    jnz t_loop
t_done:

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d
