    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # align stack

    movq    %rdi, %r14            # n
    movq    %rsi, %r13            # tw
    movq    %rdx, %r12            # x
    movq    %rcx, %rbx            # y

    # If n == 1, just copy x[0] to y[0]
    cmpq    $1, %r14
    jne     .Lnot_one
    movsd   (%r12), %xmm0
    movsd   %xmm0, (%rbx)
    movsd   8(%r12), %xmm0
    movsd   %xmm0, 8(%rbx)
    jmp     .Ldone

.Lnot_one:
    # Recursive FFT: split into even/odd and combine.
    # We will implement iterative in-place style: 
    # Step 1: bit-reversal permutation (can be done inline)
    # Step 2: butterflies with powers from tw array.
    # For simplicity and correctness, we'll do recursive-like with manual stack.

    # Use stack to store intermediate arrays.
    # Allocate temp space: y_out and even/odd arrays.
    movq    %r14, %rax
    shlq    $4, %rax              # 16*n bytes for y_temp
    subq    %rax, %rsp            # allocate ytemp
    movq    %rsp, %r15            # ytemp pointer

    # Allocate temp for even and odd x
    movq    %r14, %rax
    shrq    $1, %rax              # n/2
    shlq    $4, %rax              # 16*(n/2) bytes
    subq    %rax, %rsp
    movq    %rsp, %r8             # even_x
    subq    %rax, %rsp
    movq    %rsp, %r9             # odd_x
    subq    %rax, %rsp
    movq    %rsp, %r10            # even_y
    subq    %rax, %rsp
    movq    %rsp, %r11            # odd_y

    # Fill even/odd arrays
    xorq    %rcx, %rcx            # index i
.Lfill_loop:
    cmpq    %r14, %rcx
    jge     .Lfill_done
    leaq    (%r12,%rcx,8), %rax   # x + 8*i
    leaq    (%r8,%rcx,4), %rdx    # even_x + 8*(i/2)
    # even parts: x[2i], x[2i+1]
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movq    %rcx, %rsi
    shrq    $1, %rsi              # i/2
    leaq    (%r8,%rsi,8), %rdx
    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    # odd parts: x[2i+2], x[2i+3]  (if exists)
    leaq    16(%rax), %rdx
    leaq    (%r9,%rsi,8), %rcx2
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movq    %rcx2, %rdx
    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    leaq    2(%rcx), %rcx
    jmp     .Lfill_loop
.Lfill_done:

    # Recursive calls:
    # fft(n/2, tw, even_x, even_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi            # same tw
    movq    %r8, %rdx
    movq    %r10, %rcx
    call    fft

    # fft(n/2, tw, odd_x, odd_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi
    movq    %r9, %rdx
    movq    %r11, %rcx
    call    fft

    # Combine: y[k] = even[k] + tw[k]*odd[k]
    #          y[k+n/2] = even[k] - tw[k]*odd[k]
    movq    %r14, %rax
    shrq    $1, %rax               # half = n/2
    xorq    %rcx, %rcx             # k
.Lcombine_loop:
    cmpq    %rax, %rcx
    jge     .Lcombine_done

    # Load even[k] (re, im)
    leaq    (%r10,%rcx,8), %rsi
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    # Load odd[k]
    leaq    (%r11,%rcx,8), %rsi
    movsd   (%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    # Load tw[k]
    leaq    (%r13,%rcx,8), %rsi
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5

    # tw * odd  (complex multiply)
    movapd  %xmm4, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm6          # re_tw * re_odd
    mulsd   %xmm3, %xmm7          # im_tw * im_odd
    subsd   %xmm7, %xmm6          # re_res
    movapd  %xmm4, %xmm7
    mulsd   %xmm3, %xmm7          # re_tw * im_odd
    movapd  %xmm5, %xmm8
    mulsd   %xmm2, %xmm8          # im_tw * re_odd
    addsd   %xmm8, %xmm7          # im_res

    # y[k] = even + (tw*odd)
    movapd  %xmm0, %xmm2
    addsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm3
    addsd   %xmm7, %xmm3
    leaq    (%rbx,%rcx,8), %rsi
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    # y[k+half] = even - (tw*odd)
    movapd  %xmm0, %xmm2
    subsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm7, %xmm3
    leaq    (%rbx,%rcx,8), %rsi
    leaq    (%rsi,%rax,8), %rdi    # + half*16
    movsd   %xmm2, (%rdi)
    movsd   %xmm3, 8(%rdi)

    incq    %rcx
    jmp     .Lcombine_loop
.Lcombine_done:

    # Restore stack
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
