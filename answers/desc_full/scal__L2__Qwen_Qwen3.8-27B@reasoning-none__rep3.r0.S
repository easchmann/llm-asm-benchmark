    .globl scal
    .type scal, @function

scal:
    # void scal(long n, double a, double *x)
    #
    # System V calling convention for x86-64:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)
    #
    # We need to compute x[i] = a * x[i] for i = 0..n-1
    #
    # Strategy:
    #   - Load a into an XMM register
    #   - Loop through x, multiplying each element by a
    #
    # Since we're dealing with doubles (8 bytes each), we can process
    # 2 doubles at a time with SSE2 (XMM = 128 bits = 2 doubles),
    # or 4 doubles at a time with AVX (YMM = 256 bits = 4 doubles).
    #
    # Let's use AVX (256-bit) for efficiency if available, but the
    # problem says we may use SSE2, AVX, AVX2. Let's use YMM registers
    # for 4 doubles at a time.
    #
    # However, we need to be careful: the problem says "Do not assume
    # particular values" for n. We need to handle any n >= 1.
    #
    # Let's do:
    #   - Handle the main body in chunks of 4 doubles (using YMM)
    #   - Handle the remainder (1-3 doubles) individually or in smaller chunks

    movq    %rdi, %r8          # save n in r8
    movupd  %xmm0, %xmm1       # save a in xmm1 (we'll use this for SSE)
    vmovsd  %xmm0, %ymm0       # load a into ymm0, broadcast to both halves
    # Actually, we need to broadcast a to all 4 lanes of YMM.
    # vmovsd copies from XMM to YMM low 64 bits only. Let's use vbroadcastsd.
    # But %xmm0 is in a register, and vbroadcastsd takes a memory operand or
    # a 64-bit register? No, vbroadcastsd mem64 or xmm/mem.
    # Let's just use vmovsd to get a in the low qword of ymm0, then we can
    # use it carefully, or better yet, use vmovsd and then multiply.
    #
    # Actually, for the multiply, if we use vmulpd ymm, ymm, ymm, we need
    # all 4 lanes of the scalar to be 'a'. Let's do it properly:
    #
    # Move a to a memory location or use vbroadcastsd from a stack slot.
    # Or simpler: use XMM (SSE2) processing 2 at a time. That's safer and
    # still efficient.

    # Let me reconsider: use SSE2 with 2 doubles per iteration.
    # This is simpler and avoids broadcasting issues.

    vmovsd  %xmm0, %xmm1       # xmm1 = a (in the low 64 bits)
    # We need to broadcast a to both halves of xmm1 for vmulpd.
    # Let's just use a temporary approach: store a on stack, then broadcast.

    # Actually, the simplest: use vmovsd to copy, then we can use
    # vinsertf128 or just process with vmulpd if both halves have 'a'.
    # vmovsd only sets the low 64 bits. The high 64 bits are undefined.
    # So we need to broadcast. Let's use a stack slot.

    subq    $8, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %xmm1   # xmm1 now has 'a' in both halves
    addq    $8, %rsp

    movq    %rsi, %r9          # r9 = x pointer
    movq    %r8, %rcx          # rcx = loop counter (n)

    # Main loop: process 2 doubles at a time while we have at least 2
    # We can do a few unrollings for efficiency, but let's keep it simple
    # with a loop that processes 2 doubles per iteration.

    # Count of elements remaining
    movq    %rcx, %rax         # rax = n (number of elements)

    # We'll loop: while rax >= 2, process 2, decrement by 2
    # Then handle remainder of 0 or 1.

    jmp     .Lcheck_odd

.Lmain_loop:
    # Process 2 doubles: load x[0] and x[1], multiply by a, store back
    # r9 points to current position, 2 doubles = 16 bytes = one XMM
    movupd  (%r9), %xmm2       # load 2 doubles
    vmulpd  %xmm1, %xmm2, %xmm2  # multiply by a
    movupd  %xmm2, (%r9)      # store back
    addq    $16, %r9          # advance pointer by 16 bytes
    subq    $2, %rax          # decrement counter by 2
    subq    $2, %rcx

.Lcheck_odd:
    cmpq    $2, %rax
    jge     .Lmain_loop

    # Handle remainder: if rax == 1, process 1 more double
    cmpq    $1, %rax
    jne     .Ldone

    # Process 1 remaining double
    movsd   (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%r9)

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
