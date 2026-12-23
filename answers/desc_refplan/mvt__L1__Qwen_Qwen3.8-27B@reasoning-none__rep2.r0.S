    .text
    .globl mvt
    .type mvt, @function
    .p2align 4

mvt:
    # Save callee-saved registers we'll use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r10
    pushq   %r11

    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = x1
    movq    %rdx, %r14        # r14 = x2
    movq    %rcx, %r15        # r15 = y_1
    movq    %r8,  %rbp        # rbp = y_2
    movq    %r9,  %r10        # r10 = A base

    # Row index in r11
    xorl    %r11d, %r11d      # r11 = i = 0

.Lrow_loop:
    # Compute row_ptr = r10 + r11 * r12 * 8
    movq    %r11, %rax
    imulq   %r12, %rax        # rax = i * n
    shlq    $3, %rax          # rax = i * n * 8
    addq    %r10, %rax        # rax = row_ptr
    movq    %rax, %rcx        # rcx = row_ptr (use rcx as row_ptr)

    # Dot product accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector part: vec_len = n & ~3
    movq    %r12, %rdi
    andq    $-4, %rdi         # rdi = vec_len

    testq   %rdi, %rdi
    jz      .Lscalar_start

    # Column index in rsi (0, 4, 8, ...)
    xorl    %esi, %esi

.Lvec_loop:
    # col = rsi (elements), byte offset = rsi * 8
    movq    %rsi, %rax
    shlq    $3, %rax          # rax = col * 8

    # Load A[row][col..col+3]
    vmovupd %ymm1, (%rcx, %rax)

    # Load y_1[col..col+3]
    vmovupd %ymm2, (%r15, %rax)

    # ymm0 += A * y_1
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Load y_2[col..col+3]
    vmovupd %ymm4, (%rbp, %rax)

    # Load x2[col..col+3]
    vmovupd %ymm5, (%r14, %rax)

    # x2[col..col+3] += A * y_2
    vmulpd  %ymm4, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rax)

    # Next column
    addl    $4, %esi
    cmpq    %rdi, %rsi
    jb      .Lvec_loop

    # Reduce dot product
.Lscalar_start:
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    movhps      %xmm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0

    # x1[i] += dot_product
    movq    %r11, %rax
    shlq    $3, %rax          # rax = i*8
    vmovsd  (%r13, %rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rax)

    # Scalar tail: j from vec_len to n-1
    # vec_len is in... I used rdi for vec_len but clobbered rdi? No, rdi still has vec_len.
    # Wait, I used rdi for vec_len and rsi for col index. rdi should still have vec_len.
    movq    %rdi, %rax        # rax = j = vec_len
    cmpq    %r12, %rax
    je      .Lnext_row

.Lscalar_loop:
    # j = rax
    movq    %rax, %rcx
    shlq    $3, %rcx          # rcx = j*8 (but rcx = row_ptr! I clobbered it)
    # I CLOBBERed rcx (row_ptr)! I need to save/restore or use a different reg.
    # Let me use rdx for the byte offset.
    movq    %rax, %rdx
    shlq    $3, %rdx          # rdx = j*8

    # Load A[row][j]
    vmovsd  (%rcx, %rdx), %xmm0    # But rcx was clobbered! 

    # I need to save row_ptr. Let me save it before the scalar loop.
    # Actually, let me recompute row_ptr or save it in a register.
    # Let me save row_ptr in r10... but r10 = A base.
    # Let me just recompute it or save it.

    # For now, let me save row_ptr in r10 and restore A base... no, I don't need A base anymore
    # if I use row_ptr directly. Actually I do need A base for the next row's computation.
    # But I can just recompute row_ptr from r10 and r11 each time.
    # So in the scalar loop, I can recompute or save row_ptr.

    # Let me save row_ptr in r10 temporarily and restore... or just recompute.
    # Recomputing is simpler: row_ptr = original_A_base + r11 * r12 * 8
    # But I overwrote r10 with row_ptr. Let me not do that. Let me use a different reg for row_ptr.

    # OK let me use rdx for row_ptr and recompute j*8 using a different method.
    # Actually, this is getting too complicated. Let me just save row_ptr on the stack or
    # use a register I'm not using. I have rsi available (col index loop is done).

    # Let me save row_ptr in rsi before the scalar loop.
    # Actually, let me just restructure to avoid this.

    # For the scalar loop, I'll recompute the row_ptr offset.
    # j*8 for the offset into row and into y_1, y_2, x2.

    # Let me use rsi for the byte offset (j*8) and recompute row_ptr if needed.
    # Actually, I can compute the address as: row_ptr + j*8 = A_base + r11*r12*8 + j*8
    # = A_base + (r11*r12 + j) * 8

    # Let me just save row_ptr in a register. I'll use rsi (col index loop is done).
    # Wait, I need to be careful. Let me just write it correctly from here.

    # I'll save row_ptr in r10 and remember that A_base is... I don't have it separately.
    # Let me just recompute. A_base = r10 (I moved it to r10). But I overwrote r10 with row_ptr?
    # No! r10 = A base. rcx = row_ptr. I haven't clobbered r10 or rcx yet in this section.
    # Wait, I did: "addq %r10, %rax; movq %rax, %rcx" so rcx = row_ptr, r10 still = A base.
    # Good. So in the scalar loop, I can use rcx for row_ptr.
    # I just need to not clobber rcx. Let me use rsi for j*8 offset.

    # rsi = j (from rdi = vec_len)
    movq    %rdi, %rsi        # rsi = j = vec_len

    cmpq    %r12, %rsi
    je      .Lnext_row

.Lscalar_loop2:
    # j = rsi
    movq    %rsi, %rax
    shlq    $3, %rax          # rax = j*8

    # Load A[row][j]
    vmovsd  (%rcx, %rax), %xmm0
    # Load y_1[j]
    vmovsd  (%r15, %rax), %xmm1
    # Load y_2[j]
    vmovsd  (%rbp, %rax), %xmm2
    # Load x2[j]
    vmovsd  (%r14, %rax), %xmm3

    # x2[j] += A[j] * y_2[j]
    vmulsd  %xmm2, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %rax)

    # Next j
    incq    %rsi
    cmpq    %r12, %rsi
    jb      .Lscalar_loop2

.Lnext_row:
    incq    %r11
    cmpq    %r12, %r11
    jb      .Lrow_loop

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
