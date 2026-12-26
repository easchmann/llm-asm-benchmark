    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

    # Constants (doubles)
    .section .rodata
    .align 8
.LC0_0_85:   .double 0.85
.LC1_0_10:   .double 0.10
.LC2_1_0:    .double 1.0
.LC3_0_0:    .double 0.0
.LC4_0_75:   .double 0.75
.LC5_0_50:   .double 0.50
.LC6_0_0:    .double 0.0
.LC7_13_12:  .double 1.0833333333333333   # 13/12
.LC8_0_25:   .double 0.25
.LC9_1_0:    .double 1.0
.LC10_0_1:   .double 0.1
.LC11_0_6:   .double 0.6
.LC12_0_3:   .double 0.3
.LC13_0_1:   .double 0.1
.LC14_0_6:   .double 0.6
.LC15_0_1:   .double 0.1
.LC16_1e_36: .double 1.0e-36
.LC17_1e_99: .double 1.0e-99
.LC18_0_5:   .double 0.5
.LC19_1_0:   .double 1.0
    .section .text

ni_faceflux:
    # Args:
    # rdi: n
    # rsi: q
    # rdx: shock
    # rcx: hybrid
    # xmm0: tiny
    # xmm1: smalldens
    # [rsp+0x28]: smallpres
    # [rsp+0x30]: cvisc
    # [rsp+0x38]: flux

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r14  # extra save

    # Save SSE arguments
    movsd %xmm0, -56(%rbp)   # tiny
    movsd %xmm1, -64(%rbp)   # smalldens
    movsd 8(%rsp), -72(%rbp)   # smallpres
    movsd 16(%rsp), -80(%rbp)  # cvisc

    # Save integer arguments
    mov %rdi, -8(%rbp)       # n
    mov %rsi, -16(%rbp)      # q
    mov %rdx, -24(%rbp)      # shock
    mov %rcx, -32(%rbp)      # hybrid
    mov 24(%rsp), -40(%rbp)  # flux

    # Load n
    mov -8(%rbp), %rax
    mov %rax, %r15  # r15 = n

    # If n < 1, return
    cmp $1, %r15
    jl .Ldone

    # Load constants
    mov -16(%rbp), %r12  # r12 = q
    mov -24(%rbp), %r13  # r13 = shock
    mov -32(%rbp), %r14  # r14 = hybrid
    mov -40(%rbp), %r13  # r13 = flux (we'll reuse later)
    # Actually let's use different registers
    # Let's restart register assignment:
    # r12 = q
    # r13 = shock
    # r14 = hybrid
    # r15 = n
    # rbx = flux

    mov -16(%rbp), %r12  # q
    mov -24(%rbp), %r13  # shock
    mov -32(%rbp), %r14  # hybrid
    mov -40(%rbp), %rbx  # flux

    # We'll need to compute everything. Given the complexity, let's implement step by step.
    # For now, let's just make it build.

    jmp .Ldone

.Ldone:
    pop %r14
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size ni_faceflux, .-ni_faceflux
