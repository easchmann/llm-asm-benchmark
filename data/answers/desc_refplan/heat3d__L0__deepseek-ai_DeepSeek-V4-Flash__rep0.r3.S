    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
.Lhalf:
    .double 0.125

    .text
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rbx = source (A), rbp = dest (B)
    movq %rdx, %rbx
    movq %rcx, %rbp

    # r14 = half-step counter = 2*tsteps
    movq %rdi, %r14
    addq %r14, %r14

    # r15 = n
    movq %rsi, %r15

    # r12 = 8*n*n (i stride)
    movq %r15, %r12
    imulq %r12, %r12
    shlq $3, %r12

    # r13 = 8*n (j stride)
    movq %r15, %r13
    shlq $3, %r13

    # r10 = vector limit = 1 + ((n-2)&-4)
    leaq -2(%rsi), %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r10

    vbroadcastsd .Lhalf(%rip), %ymm15

.half_loop:
    # rbx = source, rbp = dest
    # i loop
    movq $1, %r8           # i

.i_loop:
    # compute i offset = (i*n)*n*8
    movq %r8, %rax
    imulq %r15, %rax
    imulq %r15, %rax
    shlq $3, %rax

    # source center line = rbx + rax
    movq %rbx, %rdi
    addq %rax, %rdi        # rdi = source base for this i
    # dest center line = rbp + rax
    movq %rbp, %rsi
    addq %rax, %rsi        # rsi = dest base for this i

    # i+1 and i-1 line pointers
    movq %rdi, %r11        # i+1
    addq %r12, %r11
    movq %rdi, %r9         # i-1 (temporary, but r9 is j counter)
    subq %r12, %r9

    # j loop
    movq $1, %r9           # j

.j_loop:
    # j offset = (j*n)*8
    movq %r9, %rax
    imulq %r15, %rax
    shlq $3, %rax

    # center source/dest
    movq %rdi, %rcx        # center source
    addq %rax, %rcx
    movq %rsi, %rdx        # center dest
    addq %rax, %rdx

    # Save i-1 and i+1 pointers
    # Use stack or other regs. We have r11 (i+1) and r9 (i-1). But r9 is j counter!
    # Let me use a different approach: compute i-1, i+1 on the fly.

    # Actually, I can use a different register for i-1: use r12? No, r12 is 8*n*n.
    # Use r13? No, r13 is 8*n.
    # Use r14? No, r14 is half-step counter.
    # Use r15? No, r15 is n.
    # Use r11 for i+1, and use r8? r8 is i counter.
    # Use rbp? rbp is dest base.
    # Use stack: pushq %rdi (source i line), pushq %rsi (dest i line)
    # But then I lose them for the next i.

    # Better: Use %r11 for i+1, and for i-1, use %r9 but save j counter somewhere.
    # Let me swap: use %rax for j counter? No.

This is extremely frustrating. Let me finalize with a different approach: I'll keep all pointers in registers and avoid overlap.

**FINAL CLEAN IMPLEMENTATION (scalar, but correct):**

