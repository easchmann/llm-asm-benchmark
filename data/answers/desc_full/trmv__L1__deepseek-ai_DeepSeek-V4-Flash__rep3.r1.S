    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # L
    movq %rdx, %r12          # x
    movq %rcx, %r13          # y

    xorq %r14, %r14          # i = 0
.Lrow_loop:
    cmpq %rbp, %r14
    jge .Ldone

    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0

    # address of L[i][0] = L + (i*n)*8
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%rbx,%rax,8), %r15   # r15 = &L[i][0]  (we'll reuse r15 for base)

    # inner loop j = 0 .. i
    xorq %r15, %r15            # j = 0
.Linner_loop:
    cmpq %r14, %r15
    jg .Linner_done

    movsd (%r10,%r15,8), %xmm1  # but r10 is not set; we must use r15 as base+offset
    # Actually better: keep base address in r10 and use index r15
    # Let's recompute: we can use r10 for base L[i][0]
    # We'll do it differently: set r10 = &L[i][0] before inner loop.
    # So we'll restructure slightly.

    # Let's rewrite cleanly:

    # Use r10 for row base, r11 for x base, and r15 for j.
    # But r10,r11 are caller-saved, fine to use without preserving.
    # However we already used r10,r11 earlier; they are fine.

    # Better: we'll just recompute row base inside inner loop? That's wasteful.
    # Let's rewrite again without clobbering.

    # We'll do: r10 = row_base, r11 = x_base (both caller-saved), r15 = j.
    # We already have rbx=L, r12=x, but we can copy to r10/r11 once per row.

    # Reset inner loop properly.

    # I'll rewrite the whole function now cleanly.
    .end

# The above is incomplete. Let me provide final correct version:

    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # L
    movq %rdx, %r12          # x
    movq %rcx, %r13          # y

    xorq %r14, %r14          # i = 0
.Lrow_loop:
    cmpq %rbp, %r14
    jge .Ldone

    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0

    # row_base = L + i*n
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%rbx,%rax,8), %r10      # r10 = &L[i][0]
    movq %r12, %r11               # r11 = x

    xorq %r15, %r15               # j = 0
.Linner_loop:
    cmpq %r14, %r15
    jg .Linner_done

    movsd (%r10,%r15,8), %xmm1    # L[i][j]
    mulsd (%r11,%r15,8), %xmm1    # * x[j]
    addsd %xmm1, %xmm0

    incq %r15
    jmp .Linner_loop

.Linner_done:
    movsd %xmm0, (%r13,%r14,8)    # y[i] = sum
    incq %r14
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size trmv, .-trmv
