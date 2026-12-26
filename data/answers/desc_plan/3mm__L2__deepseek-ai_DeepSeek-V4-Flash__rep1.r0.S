    .text
    .globl mm3

mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store original size arguments in callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r14          # nl
    movq    %r8,  %r15          # nm

    # Load pointer arguments
    movq     8(%rsp), %r10      # A
    movq     16(%rsp), %r11     # B
    movq     24(%rsp), %r8      # F
    movq     32(%rsp), %r9      # C
    movq     40(%rsp), %rax     # D
    movq     48(%rsp), %rcx     # G

    # Save extra pointers in callee-saved (already used rbx..r15)
    # we need: E = passed in r9 originally, but we can save it later.
    # Save E pointer: we'll use stack.

    # Place E pointer from original r9 into a free callee-saved: we used r15 for nm, but can steal? 
    # Better: store E somewhere: push r9 at entry? Use a temporary on stack.
    # We'll just push original r9 on stack for now.
    pushq   %r9                 # save E pointer on stack (will pop later)

    # Another approach: Use rdi ourselves for loop, keep E pointer in stack.
    # For clarity, I'll code in full.

    # Phase 1: E = A*B
    # rbx=ni, r12=nj, r13=nk
    # E pointer is at (%rsp) (we pushed it)
    # A=r10, B=r11

    xorl    %eax, %eax          # i = 0
.L1_i:
    cmpq    %rbx, %rax
    jge     .L1_i_end

    xorl    %edx, %edx          # j = 0
.L1_j:
    cmpq    %r12, %rdx
    jge     .L1_j_end

    # E(i,j) address: E + (i*nj + j)*8
    movq    %r12, %rsi
    imulq   %rax, %rsi
    addq    %rdx, %rsi
    movq    (%rsp), %rdi        # E pointer
    leaq    (%rdi,%rsi,8), %rsi # &E[i][j]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator

    # Arow = A + i*nk
    movq    %r13, %rsi
    imulq   %rax, %rsi
    leaq    (%r10,%rsi,8), %rsi # &A[i][0]

    # Bcol = B + j
    leaq    (%r11,%rdx,8), %rdi # &B[0][j]

    xorl    %ecx, %ecx          # k = 0
.L1_k:
    cmpq    %r13, %rcx
    jge     .L1_k_end

    movq    %r13, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jl      .L1_k_scalar

    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    movq    %r12, %r8
    shlq    $5, %r8             # nj*32
    addq    %r8, %rdi
    addq    $4, %rcx
    jmp     .L1_k

.L1_k_scalar:
    movsd   (%rsi), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    movq    %r12, %r8
    shlq    $3, %r8              # nj*8
    addq    %r8, %rdi
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L1_k_scalar

.L1_k_end:
    vmovsd  %xmm0, (%rsi)
    # vmovsd only writes low 64 bits of ymm0, fine for scalar store

    incq    %rdx
    jmp     .L1_j
.L1_j_end:
    incq    %rax
    jmp     .L1_i
.L1_i_end:

    # Phase 2: F = C*D
    # r12=nj, r14=nl, r15=nm
    # C=r9, D=rax, F=r8
    # restore C pointer from saved? We have C in r9, D in rax (saved), F in r8
    # store D pointer? we can use another register, but rbx..r15 are used for sizes.
    # We can reuse r10, r11 as scratch now.
    # We'll push C,D,F pointers, pop later.

    # Save D pointer (rax) to stack, save C pointer (r9) -> stack, F(r8)->stack
    pushq   %r8                 # save F
    pushq   %r9                 # save C
    pushq   %rax                # save D

    # Now loop: i = 0 to nj-1, j = 0 to nl-1
    xorl    %eax, %eax          # i = 0
.L2_i:
    cmpq    %r12, %rax
    jge     .L2_i_end

    xorl    %ecx, %ecx          # j = 0
.L2_j:
    cmpq    %r14, %rcx
    jge     .L2_j_end

    # F(i,j) = (F at stack offset 24? no we just pushed)
    # F pointer is at 16(%rsp) now (since we pushed rax, r9, r8: top is r8, then r9, then rax at 16)
    movq    16(%rsp), %rdi      # C
    movq    24(%rsp), %rsi      # D
    movq    8(%rsp), %r8        # F

    # F(i,j) = ...
    # compute F addr: i*nl + j
    movq    %r14, %r9
    imulq   %rax, %r9
    addq    %rcx, %r9
    leaq    (%r8,%r9,8), %r8    # &F[i][j]

    vxorpd  %ymm0, %ymm0, %ymm0
    # Crow = C + i*nm
    movq    %r15, %r9
    imulq   %rax, %r9
    leaq    (%rdi,%r9,8), %rdi  # &C[i][0]

    # Dcol = D + j
    leaq    (%rsi,%rcx,8), %rsi # &D[0][j]

    xorl    %edx, %edx          # k = 0
.L2_k:
    cmpq    %r15, %rdx
    jge     .L2_k_end

    movq    %r15, %r9
    subq    %rdx, %r9
    cmpq    $4, %r9
    jl      .L2_k_scalar

    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rdi
    movq    %r14, %r9
    shlq    $5, %r9             # nl*32
    addq    %r9, %rsi
    addq    $4, %rdx
    jmp     .L2_k

.L2_k_scalar:
    movsd   (%rdi), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rdi
    movq    %r14, %r9
    shlq    $3, %r9              # nl*8
    addq    %r9, %rsi
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L2_k_scalar

.L2_k_end:
    vmovsd  %xmm0, (%r8)

    incq    %rcx
    jmp     .L2_j
.L2_j_end:
    incq    %rax
    jmp     .L2_i
.L2_i_end:

    # cleanup the pushed pointers
    addq    $24, %rsp           # remove saved F,C,D

    # Phase 3: G = E*F
    # ni=rbx, nj=r12, nl=r14
    # E pointer is at original (we pushed at start) -> it's at (%rsp) now (still there)
    # F pointer restored? we popped? Actually after phase 2 we had pushed F (r8), C, D then popped 24 bytes, so stack now: original saved regs? 
    # Wait we pushed rbx,r12,r13,r14,r15 at entry, then also pushed r9 (E) at start, then we pushed F,C,D for phase 2 and then popped them, so stack top is E again.

    # G pointer is in rcx (saved) from entry? Actually we set rcx = G at beginning but G was in rcx originally? We moved G to rcx? Yes: movq 48(%rsp), %rcx at start, but we then used rcx for other things. Let's restore G pointer from stack? We'll put it in a reg.

    movq    48(%rsp), %r8       # G again (stack arg) - but might have shifted? we didn't shift after entry.
    # Actually at entry we had G at 48(%rsp), and we haven't changed that. So we can use.

    # E is at (%rsp) (we pushed it at beginning)
    # F pointer: we saved F in phase 2 pop, but we can recompute or restore from where? We had F in r8 at phase 2 start, and now r8 is free after phase 2.
    # We need F pointer: we had it originally at 24(%rsp) from argument list. Load it again.
    movq    24(%rsp), %r8       # F pointer

    # Now compute G = E*F
    # Loop i=0..ni-1, j=0..nl-1, k=0..nj-1

    xorl    %eax, %eax          # i = 0
.L3_i:
    cmpq    %rbx, %rax
    jge     .L3_i_end

    xorl    %ecx, %ecx          # j = 0
.L3_j:
    cmpq    %r14, %rcx
    jge     .L3_j_end

    # G(i,j) = ...
    movq    %r14, %r9
    imulq   %rax, %r9
    addq    %rcx, %r9
    leaq    (%r8,%r9,8), %r9    # &G[i][j]

    # E row i
    movq    %r12, %rsi
    imulq   %rax, %rsi
    movq    (%rsp), %rdi        # E
    leaq    (%rdi,%rsi,8), %rsi # &E[i][0]

    # F column j
    movq    24(%rsp), %rdi      # F
    leaq    (%rdi,%rcx,8), %rdi # &F[0][j]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx          # k = 0
.L3_k:
    cmpq    %r12, %rdx
    jge     .L3_k_end

    movq    %r12, %r10
    subq    %rdx, %r10
    cmpq    $4, %r10
    jl      .L3_k_scalar

    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    movq    %r14, %r10
    shlq    $5, %r10             # nl*32
    addq    %r10, %rdi
    addq    $4, %rdx
    jmp     .L3_k

.L3_k_scalar:
    movsd   (%rsi), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    movq    %r14, %r10
    shlq    $3, %r10              # nl*8
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .L3_k_scalar

.L3_k_end:
    vmovsd  %xmm0, (%r9)

    incq    %rcx
    jmp     .L3_j
.L3_j_end:
    incq    %rax
    jmp     .L3_i
.L3_i_end:

    # clean up: pop saved E pointer
    addq    $8, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
