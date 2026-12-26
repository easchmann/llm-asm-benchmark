# void fft(long n, const double *tw, const double *x, double *y)
# Recursive Cooley-Tukey, decimation in time.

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
    sub $8, %rsp

    # rdi=n, rsi=tw, rdx=x, rcx=y
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = tw
    movq %rdx, %r13      # r13 = x
    movq %rcx, %r14      # r14 = y

    movq %rbx, %r15
    sarq $1, %r15         # r15 = n/2 (half)

    # Step 1: gather evens of x into y[0 .. half-1], odds into y[half .. n-1]
    xorq %rax, %rax       # rax = j (source index into x, complex units)
    xorq %rbp, %rbp       # rbp = k (dest index for evens, into y)
.Lgather_loop:
    cmpq %r15, %rbp
    jge  .Lgather_done
    # even element: x[2*j] -> y[k]
    movq %rax, %rcx
    shlq $1, %rcx          # rcx = 2*j
    shlq $4, %rcx          # rcx = 16*2*j (byte offset)
    leaq (%r13, %rcx), %rdx   # address x + 16*(2*j)
    movq %rbp, %rsi
    shlq $4, %rsi          # rsi = 16*k
    leaq (%r14, %rsi), %rdi  # address y + 16*k
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    # odd element: x[2*j+1] -> y[half + k]
    leaq 16(%rdx), %rdx    # x + 16*(2*j) + 16 = x[2*j+1]
    movq %rbp, %rsi
    addq %r15, %rsi
    shlq $4, %rsi          # rsi = 16*(half+k)
    leaq (%r14, %rsi), %rdi
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    incq %rax
    incq %rbp
    jmp .Lgather_loop
.Lgather_done:

    # Step 2: recursively FFT, using x's buffer area as scratch destination.
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%r14), %rdx            # y lower half (evens) as source
    leaq (%r13), %rcx            # x as destination scratch (lower half)
    call fft

    movq %r15, %rsi
    shlq $4, %rsi                # 16*half
    movq %r15, %rdi
    movq %r12, %rbp
    movq %r12, %rsi
    # recompute properly below
    movq %r15, %rdi
    movq %r12, %rsi
    movq %r15, %rax
    shlq $4, %rax                # byte offset of half
    leaq (%r14, %rax), %rdx      # y upper half (odds) as source
    leaq (%r13, %rax), %rcx      # x upper half as destination scratch
    call fft

    # Step 3: combine: for k in [0, half):
    #   E = x[k], O = x[half+k], T = tw[k]
    #   y[k] = E + T*O
    #   y[k+half] = E - T*O
    xorq %rax, %rax         # rax = k
.Lcombine_loop:
    cmpq %r15, %rax
    jge  .Lcombine_done

    movq %rax, %rsi
    shlq $4, %rsi
    leaq (%r13, %rsi), %rdx     # &x[k]  (E)

    movq %rax, %rsi
    addq %r15, %rsi
    shlq $4, %rsi
    leaq (%r13, %rsi), %rcx     # &x[half+k] (O)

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

    movq %rax, %rsi
    shlq $4, %rsi
    leaq (%r14, %rsi), %rdi     # &y[k]
    movsd %xmm10, (%rdi)
    movsd %xmm11, 8(%rdi)

    movq %rax, %rsi
    addq %r15, %rsi
    shlq $4, %rsi
    leaq (%r14, %rsi), %rdi     # &y[half+k]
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
