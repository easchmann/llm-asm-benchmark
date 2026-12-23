.file "jacobi1d.s"
.section .rodata
.align 8
.LC0:
    .double 3.0

.text

# Macro for one sweep: compute dest[i] = (src[i-1] + src[i] + src[i+1]) / 3
# for i = 1 .. n-2
# Parameters:
#   src  - register holding pointer to source array
#   dest - register holding pointer to destination array
# Uses r8-r11, rax, rbx (n) as scratch, and ymm15/xmm15 constant 3.0
.macro SWEEP src, dest
    leaq -2(%rbx), %rax        # m = n-2
    movq %rax, %r9             # remainder
    shrq $2, %rax              # vec_count = m / 4
    movq %rax, %r8
    andq $3, %r9               # remainder = m % 4

    movq $1, %r10              # i = 1 (start of interior)
    testq %r8, %r8
    jz .Lskip_vec_\@

.Lloop_vec_\@:
    leaq (\src,%r10,8), %r11   # r11 = src + i*8
    vmovupd -8(%r11), %ymm1    # src[i-1 .. i+2]
    vmovupd (%r11), %ymm2      # src[i   .. i+3]
    vmovupd 8(%r11), %ymm3     # src[i+1 .. i+4]
    vaddpd %ymm1, %ymm2, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm15, %ymm0, %ymm0  # ymm0 = (sum)/3
    leaq (\dest,%r10,8), %r11
    vmovupd %ymm0, (%r11)

    addq $4, %r10
    decq %r8
    jnz .Lloop_vec_\@

.Lskip_vec_\@:
    testq %r9, %r9
    jz .Ldone_\@

.Lloop_scalar_\@:
    leaq (\src,%r10,8), %r11
    movsd -8(%r11), %xmm0
    addsd (%r11), %xmm0
    addsd 8(%r11), %xmm0
    divsd %xmm15, %xmm0
    leaq (\dest,%r10,8), %r11
    movsd %xmm0, (%r11)

    incq %r10
    decq %r9
    jnz .Lloop_scalar_\@

.Ldone_\@:
.endm

.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r14   # tsteps
    movq %rsi, %rbx   # n
    movq %rdx, %r12   # A
    movq %rcx, %r13   # B

    # Constant 3.0 broadcast into ymm15 (and xmm15 low)
    leaq .LC0(%rip), %rax
    vbroadcastsd (%rax), %ymm15

.Louter:
    testq %r14, %r14
    jz .Lexit

    # B = (A), using A as source, B as destination
    SWEEP %r12, %r13

    # A = (B), using B as source, A as destination
    SWEEP %r13, %r12

    decq %r14
    jmp .Louter

.Lexit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size jacobi1d, .-jacobi1d
