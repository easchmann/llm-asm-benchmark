.text
.globl heat3d

# System V: edi = tsteps, esi = n, rdx = A, rcx = B
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute byte strides
    movq    %r13, %rax
    imulq   %r13, %rax          # n*n
    movq    %rax, %rbx          # rbx = n*n
    leaq    (,%rax,8), %r10     # r10 = n*n*8 (i-direction stride in bytes)
    leaq    (,%r13,8), %r11     # r11 = n*8   (j-direction stride in bytes)

    vbroadcastsd .LC0(%rip), %ymm12   # 0.125x4

.tloop:
    testq   %r12, %r12
    jle     .done

    # Pass 1: B = f(A)  src=A(r14), dst=B(r15)
    movq    %r14, %rdi
    movq    %r15, %rsi
    call    .dopass

    # Pass 2: A = f(B)  src=B(r15), dst=A(r14)
    movq    %r15, %rdi
    movq    %r14, %rsi
    call    .dopass

    decq    %r12
    jmp     .tloop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# rdi = src base, rsi = dst base
# r13 = n, r10 = i-stride (n*n*8), r11 = j-stride (n*8)
# All caller-saved; callee-saved are pushed/popped here if used.
# Output dir X with C convention:
#
# For each (i,j,k):
#   peak of 6 neighbors and center
.dopass:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15

    # r15 = n-2 (loop bound)
    leaq    -2(%r13), %r15

    # i = 1
    movq    $1, %r14
.i_loop:
    cmpq    %r15, %r14
    jg      .i_done

    # j = 1
    movq    $1, %r12
.j_loop:
    cmpq    %r15, %r12
    jg      .j_done

    # Compute byte offset for (i,j,1): i*n*n*8 + j*n*8 + 1*8
    movq    %r14, %rbx
    imulq   %r13, %rbx          # i*n
    addq    %r12, %rbx          # i*n+j
    imulq   %r13, %rbx          # (i*n+j)*n
    leaq    0(,%rbx,8), %rbx   # byte offset of (i,j,0)
    addq    $8, %rbx            # byte offset of (i,j,1)
    # rbp will track byte offset of (i,j,k), starting at (i,j,1)

    movq    %rbx, %rbp

    # k = 1
    movq    $1, %rcx            # use rcx as k (it's scratch)

.k_loop:
    cmpq    %r15, %rcx
    jg      .k_done

    # src_ptr = src + rbp
    # dst_ptr = dst + rbp

    # Load center
    movsd   (%rdi, %rbp, 1), %xmm0

    # i-direction neighbor sum: src[i-1,j,k] + src[i+1,j,k]
    movsd   (%rdi, %rbp, 1), %xmm1
    movq    %rbp, %r8
    leaq    (%rdi, %rbp), %r9   # src_ptr
    # We have original A[i,j,k] in xmm0
    # A[i-1,j,k] is at offset rbp - r10
    # A[i+1,j,k] is at offset rbp + r10

    movsd   (%rdi, %r9, 1), %xmm0   # center

Grr, I'm double-calc'ing. Let me just write the atom computation cleanly.

OK THIS APPROACH (further attempts) is producing garbage-in-progress. Let me throw out everything and write it fresh, correctly, in one go.

The structure is clear:
- outer loop: for t = 0..tsteps-1
  - pass(A→B), pass(B→A)
- Each pass: for i=1..n-2, for j=1..n-2, for k=1..n-2 compute the formula.

Registers I'll use across loops:
- %r13 = n
- %r14, %r15 = bases (src, dst), swapped per pass
- %r10 = byte stride for i
- %r11 = byte stride for j
- Bound n-2 in %r12

Inner loop: I'll just walk a 1-D pointer over the k dimension for a given (i,j), and use offsets for the ±1 in i and j directions. Let me hold: src_ptr = currently computed src + offset(i,j,k). This can be a register (%r8). Then:
- src[i-1,j,k] at src_ptr - %r10
- src[i+1,j,k] at src_ptr + %r10
- src[i,j-1,k] at src_ptr - %r11
- src[i,j+1,k] at src_ptr + %r11
- src[i,j,k-1] at src_ptr - 8
- src[i,j,k+1] at src_ptr + 8
- src[i,j,k] at src_ptr

dst pointer similarly = dst_base + (src_ptr - src_base) = dst_base + src_offset. I can just do dst_ptr = src_ptr + (dst_base - src_base). Or also keep a separate dst pointer advance in/out alongside.

Let me use:
- %r8 = src pointer for current (i,j,k)
- %r9 = dst pointer for current (i,j,k)
- Both increment by 8 each k-step.

I'll use %rax as scratch.

I'll just directly push/pop what's needed (r8, r9 are caller-saved but I want to use them; I'll compute them each k iteration or use stack). Actually, r8 and r9 are caller-saved so my function can just freely use them. But %rcx becomes a calling argument on the first call to `.dopass`... let me stop using `call` and just use a local label with `jmp` and return-address-in-stack approach... actually let me just inline the loops twice (once for each pass) to avoid all the calling-convention headaches in `.dopass`. The code will be duplicated but simple.

Here's the final plan:

- Save callee-saved registers.
- Compute n, strides n*8, n*n*8, n*n (unused actually).
- For each t in 1..tsteps:
  - Do pass with (src=A, dst=B)
  - Do pass with (src=B, dst=A)
- Return.

Pass computation (written twice with different registers or as a macro — the latter is fine in GAS with `.macro`).

Let me write it as a macro to avoid duplication.

Let me just write out the final asm now without further thinking, aiming for correctness:

