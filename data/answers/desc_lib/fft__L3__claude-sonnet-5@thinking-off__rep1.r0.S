# void fft(long n, const double *tw, const double *x, double *y)
# Recursive Cooley-Tukey, decimation in time.
# y is used as scratch: we place x's even-indexed elements (by value, contiguous)
# into y[0 .. n/2-1], and x's odd-indexed elements into y[n/2 .. n-1],
# recursively FFT each half in place, then combine using twiddle factors.

.text
.globl fft
.type fft, @function

fft:
    # args: rdi=n, rsi=tw, rdx=x, rcx=y
    cmpq $1, %rdi
    jne  .Lrecurse

    # base case n == 1: y[0] = x[0] (copy one complex number: 2 doubles)
    movq (%rdx), %rax
    movq %rax, (%rcx)
    movq 8(%rdx), %rax
    movq %rax, 8(%rcx)
    ret

.Lrecurse:
    # Save callee-saved regs we will use across recursive calls.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # stack: need to keep it 16-byte aligned for calls; we pushed 6 regs (48 bytes)
    # plus the return address already on stack before our pushes: at entry (after call)
    # rsp % 16 == 8 (since caller's call pushed 8 bytes). After 6 pushes (48 bytes),
    # rsp % 16 == 8 still (8+48=56, 56%16=8). We'll adjust with a sub of 8 to align.
    sub $8, %rsp

    # rdi=n, rsi=tw, rdx=x, rcx=y
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = tw
    movq %rdx, %r13      # r13 = x
    movq %rcx, %r14      # r14 = y

    movq %rbx, %r15
    sarq $1, %r15         # r15 = n/2 (half)

    # Step 1: gather evens of x into y[0 .. half-1], odds into y[half .. n-1]
    # y is addressed in units of complex numbers (16 bytes each).
    xorq %rax, %rax       # rax = j (source index into x, complex units)
    xorq %rbp, %rbp        # rbp = k (dest index for evens, into y)
.Lgather_loop:
    cmpq %r15, %rbp
    jge  .Lgather_done
    # even element: x[2*j] -> y[k]
    movq %rax, %rcx
    shlq $1, %rcx          # rcx = 2*j
    leaq (%r13, %rcx, 16), %rdx   # address x + 16*(2*j)
    leaq (%r14, %rbp, 16), %rdi  # address y + 16*k
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    # odd element: x[2*j+1] -> y[half + k]
    leaq 16(%rdx), %rdx    # x + 16*(2*j) + 16 = x[2*j+1]
    movq %rbp, %rsi
    addq %r15, %rsi
    leaq (%r14, %rsi, 16), %rdi
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    incq %rax
    incq %rbp
    jmp .Lgather_loop
.Lgather_done:

    # Step 2: recursively FFT y[0..half-1] in place using x's buffer area as scratch output?
    # We need a destination buffer distinct from source per recursion contract
    # (x and y must not overlap). We'll use y itself as both x and y is NOT allowed
    # (same pointer for src/dst). Instead, do it the standard way: recurse with
    # src = y_half_region copied into a temp, OR simply implement an in-place-safe
    # variant: recurse FFT(half, tw2, y_lower, y_lower) is disallowed by overlap req
    # for the *caller* but our own recursive calls are internal; the overlap
    # constraint applies to the top-level contract, but to be safe and correct,
    # we use x's original buffer region as scratch destination, then copy back.

    # Use x (r13) as scratch destination for the recursive results since x is
    # no longer needed after gathering.
    # FFT(half, tw_half, y_lower, x_lower) -> result in x[0..half-1]
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%r14), %rdx            # y lower half (evens) as source
    leaq (%r13), %rcx            # x as destination scratch (lower half)
    call fft

    # FFT(half, tw_half, y_upper, x_upper) -> result in x[half..n-1]
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%r14, %r15, 16), %rdx  # y upper half (odds) as source
    leaq (%r13, %r15, 16), %rcx  # x upper half as destination scratch
    call fft

    # Step 3: combine: for k in [0, half):
    #   E = x[k], O = x[half+k], T = tw[k]
    #   y[k] = E + T*O
    #   y[k+half] = E - T*O
    xorq %rax, %rax         # rax = k
.Lcombine_loop:
    cmpq %r15, %rax
    jge  .Lcombine_done

    leaq (%r13, %rax, 16), %rdx     # &x[k]  (E)
    movq %rax, %rsi
    addq %r15, %rsi
    leaq (%r13, %rsi, 16), %rcx     # &x[half+k] (O)
    leaq (%r12, %rax, 16), %rdi     # &tw[k] (T)

    movsd (%rdx), %xmm0        # E.re
    movsd 8(%rdx), %xmm1       # E.im
    movsd (%rcx), %xmm2        # O.re
    movsd 8(%rcx), %xmm3       # O.im
    movsd (%rdi), %xmm4        # T.re
    movsd 8(%rdi), %xmm5       # T.im

    # complex multiply T*O = (T.re*O.re - T.im*O.im, T.re*O.im + T.im*O.re)
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6         # T.re*O.re
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7         # T.im*O.im
    subsd %xmm7, %xmm6         # xmm6 = result.re

    movsd %xmm4, %xmm8
    mulsd %xmm3, %xmm8         # T.re*O.im
    movsd %xmm5, %xmm9
    mulsd %xmm2, %xmm9         # T.im*O.re
    addsd %xmm9, %xmm8         # xmm8 = result.im

    # y[k] = E + (result.re, result.im)
    movsd %xmm0, %xmm10
    addsd %xmm6, %xmm10        # y[k].re
    movsd %xmm1, %xmm11
    addsd %xmm8, %xmm11        # y[k].im

    # y[half+k] = E - (result.re, result.im)
    movsd %xmm0, %xmm12
    subsd %xmm6, %xmm12
    movsd %xmm1, %xmm13
    subsd %xmm8, %xmm13

    leaq (%r14, %rax, 16), %rdi     # &y[k]
    movsd %xmm10, (%rdi)
    movsd %xmm11, 8(%rdi)

    movq %rax, %rsi
    addq %r15, %rsi
    leaq (%r14, %rsi, 16), %rdi     # &y[half+k]
    movsd %xmm12, (%rdi)
    movsd %xmm13, 8(%rdi)

    incq %rax
    jmp .Lcombine_loop
.Lcombine_done:

    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size fft, .-fft
