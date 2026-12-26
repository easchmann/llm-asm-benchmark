# void fft(long n, const double *tw, const double *x, double *y)
# Recursive Cooley-Tukey, decimation in time.
# tw holds n_top/2 complex twiddles where tw[m] = e^{-2*pi*i*m/n_top}.
# fft_inner carries an extra "stride" parameter (passed on the stack)
# which is the multiplier to apply to k when indexing into the
# top-level tw array (since recursive calls work on a problem of size
# n_top / stride).

.text
.globl fft
.type fft, @function

fft:
    # args: rdi=n, rsi=tw, rdx=x, rcx=y
    subq $8, %rsp        # align stack: we'll push one more 8-byte value
    movq $1, (%rsp)       # stride = 1, passed via stack slot [rsp]
    call fft_inner
    addq $8, %rsp
    ret
.size fft, .-fft

# fft_inner(n=rdi, tw=rsi, x=rdx, y=rcx, stride=[rsp+0 at entry... ])
# Calling convention used here: stride is passed on the stack by the
# caller BEFORE the call instruction, i.e. at [rsp] at entry (so after
# the call pushes return address, stride is at [rsp+8]).
.type fft_inner, @function
fft_inner:
    # On entry: [rsp] = return address, [rsp+8] = stride
    cmpq $1, %rdi
    jne  .Lrecurse

    # base case n == 1: y[0] = x[0] (copy one complex number: 2 doubles)
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rcx)
    ret

.Lrecurse:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # stack is now: [rsp]=rbp..., and above that (higher addr) the
    # original stride is at [rsp + 6*8 + 8] = [rsp+56]
    # (6 pushed regs of 8 bytes = 48, plus return addr = 8 -> 56)

    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = tw
    movq %rdx, %r13      # r13 = x
    movq %rcx, %r14      # r14 = y

    movq 56(%rsp), %rbp  # rbp = stride for this level (saved early)

    movq %rbx, %r15
    sarq $1, %r15         # r15 = n/2 (half)

    # Allocate scratch buffer of n complex numbers (n*16 bytes) on stack,
    # keep 16-byte alignment.
    movq %rbx, %rax
    shlq $4, %rax          # n*16 bytes
    addq $31, %rax
    andq $-32, %rax
    subq %rax, %rsp
    movq %rsp, %r9         # r9 = scratch buffer base

    # Step 1: gather evens of x into scratch[0 .. half-1], odds into scratch[half .. n-1]
    xorq %rax, %rax       # rax = j (source index into x, complex units)
    xorq %rsi, %rsi       # rsi = k (dest index for evens)
.Lgather_loop:
    cmpq %r15, %rsi
    jge  .Lgather_done
    # even element: x[2*j] -> scratch[k]
    movq %rax, %rcx
    shlq $5, %rcx          # rcx = 32*j  (2*j complex = 2*j*16 = 32*j bytes)
    leaq (%r13, %rcx), %rdx   # address x + 32*j  == &x[2*j]
    movq %rsi, %rdi
    shlq $4, %rdi          # 16*k
    addq %r9, %rdi        # scratch + 16*k
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    # odd element: x[2*j+1] -> scratch[half + k]
    leaq 16(%rdx), %rdx    # x[2*j+1]
    movq %rsi, %rdi
    addq %r15, %rdi
    shlq $4, %rdi
    addq %r9, %rdi
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rdi)

    incq %rax
    incq %rsi
    jmp .Lgather_loop
.Lgather_done:

    # new stride for recursive calls = stride * 2
    movq %rbp, %r10
    shlq $1, %r10          # r10 = new stride

    # Step 2: recursively FFT scratch halves into y halves.
    # fft_inner(half, tw, scratch_lower, y_lower, new_stride)
    subq $8, %rsp
    movq %r10, (%rsp)
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%r9), %rdx            # scratch lower half (evens) as source
    leaq (%r14), %rcx            # y as destination (lower half)
    call fft_inner
    addq $8, %rsp

    # fft_inner(half, tw, scratch_upper, y_upper, new_stride)
    movq %r15, %rax
    shlq $4, %rax                # byte offset of half
    subq $8, %rsp
    movq %r10, (%rsp)
    movq %r15, %rdi
    movq %r12, %rsi
    leaq (%r9, %rax), %rdx      # scratch upper half (odds) as source
    leaq (%r14, %rax), %rcx      # y upper half as destination
    call fft_inner
    addq $8, %rsp

    # Now y[0..half-1] holds E_k, y[half..n-1] holds O_k.
    # Step 3: combine in place into y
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

    # twiddle index = k * stride (into the top-level tw array)
    movq %rax, %rsi
    imulq %rbp, %rsi
    shlq $4, %rsi
    leaq (%r12, %rsi), %rdi     # &tw[k*stride] (T)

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

    # deallocate scratch buffer: recompute size the same way as allocation
    movq %rbx, %rax
    shlq $4, %rax
    addq $31, %rax
    andq $-32, %rax
    addq %rax, %rsp

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size fft_inner, .-fft_inner
