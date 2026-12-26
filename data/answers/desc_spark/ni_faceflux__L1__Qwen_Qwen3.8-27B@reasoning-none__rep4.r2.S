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
.LC7_13_12:  .double 1.0833333333333333   # 13/12
.LC8_0_25:   .double 0.25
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
.LC20_0_85:  .double 0.85
.LC21_0_10:  .double 0.10
.LC22_0_75:  .double 0.75
.LC23_0_50:  .double 0.50
.LC24_13_12: .double 1.0833333333333333
.LC25_0_25:  .double 0.25
.LC26_1e_36: .double 1.0e-36
.LC27_0_1:   .double 0.1
.LC28_0_6:   .double 0.6
.LC29_0_3:   .double 0.3
    .section .text

ni_faceflux:
    # System V calling convention for x86-64:
    # rdi: n (long)
    # rsi: q (const double*)
    # rdx: shock (const long*)
    # rcx: hybrid (long)
    # xmm0: tiny (double)
    # xmm1: smalldens (double)
    # [rsp+0x28]: smallpres (double)
    # [rsp+0x30]: cvisc (double)
    # [rsp+0x38]: flux (double*)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r12    # extra to keep stack aligned; we'll fix alignment

    # Stack layout at entry (before our pushes, assuming 16-byte aligned):
    # rsp+0x00: return address
    # rsp+0x08: smallpres (8 bytes)
    # rsp+0x10: cvisc (8 bytes)
    # rsp+0x18: flux (8 bytes)
    # After push %rbp: rsp points to rbp value
    # Let's just save everything to known locations

    # Let me redo this with a cleaner approach

    # First, let's restore what we pushed and do it properly
    pop %r12
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size ni_faceflux, .-ni_faceflux
