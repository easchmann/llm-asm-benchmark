    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save dimensions
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8, %r15           # tmp

    # Load B, C, D from stack
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %rsi      # D

    # A is still in r9

    # Save alpha, beta
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # Phase 1: tmp = alpha * A * B
    xorl %ebp, %ebp          # i = 0
.Lp1_i:
    cmpq %rbx, %rbp
    jge .Lp2_start

    # r8 = tmp_row = tmp + i*nj
    movq %rbp, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %r8

    # rax = A_row = A + i*nk
    movq %rbp, %rax
    imulq %r13, %rax
    leaq (%r9,%rax,8), %rdx   # rdx = A_row

    # zero tmp row
    movq %r12, %rcx           # use rcx as j
    andq $-4, %rcx            # vector count
    xorl %edi, %edi           # j = 0
.Lp1_zero_vec:
    cmpq %rcx, %rdi
    jge .Lp1_zero_scalar_setup
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi,8)
    addq $4, %rdi
    jmp .Lp1_zero_vec
.Lp1_zero_scalar_setup:
    movq %r12, %rcx           # full nj
.Lp1_zero_scalar:
    cmpq %rcx, %rdi
    jge .Lp1_zero_done
    movq $0, (%r8,%rdi,8)
    incq %rdi
    jmp .Lp1_zero_scalar
.Lp1_zero_done:

    # k loop: use rdi as k (but we used rdi for j, now free)
    xorl %edi, %edi           # k = 0
.Lp1_k:
    cmpq %r13, %rdi           # k < nk
    jge .Lp1_next_i

    # s = alpha * A[i][k]
    movq %rdx, %rax           # A_row
    leaq (%rax,%rdi,8), %rax
    vmovsd (%rax), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # B_row = B + k*nj
    movq %rdi, %rax
    imulq %r12, %rax
    leaq (%r10,%rax,8), %r9   # use r9 as B_row pointer (it's free now? r9 holds A base, but we still need A for next i. Let's use another register like rcx? But we need rcx for the inner j loop. Use rsi? rsi holds D, but D is only needed for phase 2, we can save D base on stack? That's messy.

We need to preserve D base. Let's store D base somewhere else. We can push it on stack? We already have 48 bytes of pushes, we could push another? But we only have 6 callee-saved regs. We can store D base in a caller-saved that we don't clobber. Let's store D base in rbp? But rbp is used for i. 

Ok better: use r8 as tmp row (needed for inner writes), use r9 as B_row, and keep A base in a different register. We can keep A base in rax? But rax is clobbered. 

Maybe we can reload A base from r9 at the start of each i. Since r9 is A base at entry, we can just not touch r9 until we need A_row. So we'll use r9 to hold A base for the whole function.

For B_row, we can compute into rcx, but we need rcx for j inner. Let's use r11 for B_row? r11 holds C, but C is only needed for phase 2, so we can clobber r11 during phase 1? Actually phase 2 still needs C. But we can save C base on the stack or in memory. Let's store C base on stack? That's overhead.

Alternatively, just compute B_row into rsi (which holds D base). But we need D base later. We can store D base on the stack in a local variable? That's fine.

Let's store D base on the stack and C base on the stack as well. We have room in the red zone? Actually with the 6 pushes, we have 48 bytes of pushes but we can also add a few more pushes to save D and C, but that would change offsets for B, C, D — we already computed them. So not.

Simpler: we can store D base in rbp? But rbp is used for i. We can store i in another callee-saved? We don't have any left. 

Let's rethink. We can use rsi as D base, and we must not clobber rsi in phase 1. So we cannot use rsi for B_row. We can use r11 for B_row and we'll restore C base later? Actually C base is r11 at entry after loading. We can save C base on the stack before we start, or we can store it in memory. Let's just save C and D bases on the stack ourselves (using some temporary slots).

Let's allocate a small stack frame: after the 6 pushes, we also push C and D bases? That would change offsets for B, C, D. Better to store them in caller-saved regs that we can reload.

Actually, we can store D base in rbp? No, rbp is i. Let's store i in r13? But r13 is nk. We have all callee-saved used.

We have: rbx=ni, r12=nj, r13=nk, r14=nl, r15=tmp, and rbp free? We need rbp for i. That's a callee-saved too. So we have 6 callee-saved: rbx, rbp, r12, r13, r14, r15. We used all of them: rbx, rbp, r12, r13, r14, r15. So we cannot have an extra free callee-saved.

So we'll have to manage the caller-saved carefully. Let's keep:
- r9 = A base (never clobber in phase 1)
- r10 = B base (keep, but we can compute B_row into a temporary)
- r11 = C base (we'll need in phase 2; we can save it on stack? Not necessary if we are careful in phase 1 to not clobber r11. But we might need it as temporary. Let's instead keep C in a register we won't use in phase 1: e.g., keep C in r14? But r14 is nl. No.

Simpler: don't load C and D until phase 2. In phase 1 we only need B. Let's load B from stack into r10, and keep A in r9, tmp in r15, nj in r12, nk in r13, ni in rbx, nl in r14.

Then in phase 1, we have rbp = i, rdi = k, rcx = j, rax, rdx, rsi, r8 as temporaries.

We need B_row pointer. We can compute it into rsi (which is free in phase 1). That's fine because D is not loaded yet. We'll load D later.

So after loading B into r10, we don't need rsi for anything. Great.

So:
- r9 = A base
- r10 = B base
- r15 = tmp base
- rbx = ni
- r12 = nj
- r13 = nk
- r14 = nl
- rbp = i (iterator)
- rsi, rdi, rdx, rcx, rax, r8 as temporaries.

Phase 1, inner j loop: use rcx as j counter, rdx as limit, rax as pointer.

Let's write carefully:

