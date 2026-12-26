# void fft(long n, const double *tw, const double *x, double *y)
# Recursive Cooley-Tukey, decimation in time.
# Uses a scratch buffer allocated on the stack (does not modify x).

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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # rdi=n, rsi=tw, rdx=x, rcx=y
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = tw
    movq %rdx, %r13      # r13 = x
    movq %rcx, %r14      # r14 = y

    movq %rbx, %r15
    sarq $1, %r15         # r15 = n/2 (half)

    # Allocate scratch buffer of n complex numbers (n*16 bytes) on stack,
    # keep 16-byte alignment.
    movq %rbx, %rax
    shlq $4, %rax          # n*16 bytes
    addq $15, %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rsp, %rbp         # rbp = scratch buffer base

    # Step 1: gather evens of x into scratch[0 .. half-1], odds into scratch[half .. n-1]
    xorq %rax, %rax       # rax = j (source index into x, complex units)
    xorq %rsi, %rsi       # rsi = k (dest index for evens)
.Lgather_loop:
    cmpq %r15, %rsi
    jge  .Lgather_done
    # even element: x[2*j] -> scratch[k]
    movq %rax, %rcx
    shlq $1, %rcx          # rcx = 2*j
    shlq $4, %rcx          # byte offset
    leaq (%r13, %rcx), %rdx   # address x + 16*(2*j)
    movq %rsi, %rdi
    shlq $4, %rdi          # 16*k
    addq %rbp, %rdi        # scratch + 16*k
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    # odd element: x[2*j+1] -> scratch[half + k]
    leaq 16(%rdx), %rdx    # x[2*j+1]
    movq %rsi, %rdi
    addq %r15, %rdi
    shlq $4, %rdi
    addq %rbp, %rdi
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    incq %rax
    incq %rsi
    jmp .Lgather_loop
.Lgather_done:

    # Step 2: recursively FFT scratch halves into y halves.
    # fft(half, tw, scratch_lower, y_lower)
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%rbp), %rdx            # scratch lower half (evens) as source
    leaq (%r14), %rcx            # y as destination (lower half)
    call fft

    # fft(half, tw, scratch_upper, y_upper)
    movq %r15, %rax
    shlq $4, %rax                # byte offset of half
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%rbp, %rax), %rdx      # scratch upper half (odds) as source
    leaq (%r14, %rax), %rcx      # y upper half as destination
    call fft

    # Now y[0..half-1] holds E_k, y[half..n-1] holds O_k.
    # Step 3: combine in place into y using scratch as temp storage for E,O pairs
    # (we read both halves of y before writing, so we must be careful: since
    # we write y[k] and y[half+k] which are different locations than any
    # other k' we read from, in-place combine without extra copy is safe.)
    xorq %rax, %rax         # rax = k
.Lcombine_loop:
    cmpq %r15, %rax
    jge  .Lcombine_done

    movq %rax, %rsi
    shlq $4, %rsi
    leaq (%r14, %rsi), %rdx     # &y[k]  (E)

    movq %rax, %rsi
    addq %r15, %rsi
    shlq $4, %rsi
    leaq (%r14, %rsi), %rcx     # &y[half+k] (O)

    movq %rax, %rsi
    shlq $4, %rsi
    leaq (%r12, %rsi), %rdi     # &tw[k] (T)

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

    movsd %xmm10, (%rdx)
    movsd %xmm11, 8(%rdx)

    movsd %xmm12, (%rcx)
    movsd %xmm13, 8(%rcx)

    incq %rax
    jmp .Lcombine_loop
.Lcombine_done:

    movq %rbp, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size fft, .-fft
