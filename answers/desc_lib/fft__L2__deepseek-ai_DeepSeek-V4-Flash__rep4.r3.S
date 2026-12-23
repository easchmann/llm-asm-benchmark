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
    subq    $8, %rsp              # align stack to 16 bytes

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
    # Save original stack pointer
    movq    %rsp, %r15

    # Allocate for y_temp (not needed in this iterative version, but we keep a placeholder)
    movq    %r14, %rax
    shlq    $4, %rax              # 16*n bytes
    subq    %rax, %rsp

    # Allocate even_x : 16*(n/2)
    movq    %r14, %rax
    shrq    $1, %rax
    shlq    $4, %rax
    subq    %rax, %rsp
    movq    %rsp, %r9             # even_x

    # Allocate odd_x : 16*(n/2)
    subq    %rax, %rsp
    movq    %rsp, %r10            # odd_x

    # Allocate even_y : 16*(n/2)
    subq    %rax, %rsp
    movq    %rsp, %r11            # even_y

    # Allocate odd_y : 16*(n/2)
    subq    %rax, %rsp
    movq    %rsp, %r12            # odd_y (reuse r12; original x is in r12? Actually we saved it earlier)

    # r12 was used for x, restore it from saved
    movq    %rdx, %rsi            # rsi = x (pointer)
    movq    %rsi, %r12            # keep x in r12

    # Fill even_x and odd_x from x
    movq    %r14, %rax
    shrq    $1, %rax               # half = n/2
    xorq    %rcx, %rcx             # j = 0
.Lfill_loop:
    cmpq    %rax, %rcx
    jge     .Lfill_done

    # even_x[j] = x[2*j]
    movq    %rcx, %rdx
    shlq    $4, %rdx               # 16*j
    movq    %r12, %rsi
    addq    %rdx, %rsi             # &x[2*j]
    movq    %r9, %rdi
    addq    %rdx, %rdi             # &even_x[j]
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)

    # odd_x[j] = x[2*j+1]
    addq    $16, %rsi              # &x[2*j+1]
    movq    %r10, %rdi
    addq    %rdx, %rdi
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)

    incq    %rcx
    jmp     .Lfill_loop
.Lfill_done:

    # Recursive call: fft(n/2, tw, even_x, even_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi
    movq    %r9, %rdx
    movq    %r11, %rcx
    call    fft

    # fft(n/2, tw, odd_x, odd_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi
    movq    %r10, %rdx
    movq    %r12, %rcx
    call    fft

    # Combine: y[k] = even[k] + tw[k]*odd[k]
    #          y[k+n/2] = even[k] - tw[k]*odd[k]
    movq    %r14, %rax
    shrq    $1, %rax               # half = n/2
    xorq    %rcx, %rcx             # k = 0
.Lcombine_loop:
    cmpq    %rax, %rcx
    jge     .Lcombine_done

    # Load even[k]
    movq    %rcx, %rdx
    shlq    $4, %rdx               # 16*k
    movq    %r11, %rsi
    addq    %rdx, %rsi
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1

    # Load odd[k]
    movq    %r12, %rsi
    addq    %rdx, %rsi
    movsd   (%rsi), %xmm2
    movsd   8(%rsi), %xmm3

    # Load tw[k]
    movq    %r13, %rsi
    addq    %rdx, %rsi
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
    movq    %rbx, %rsi
    addq    %rdx, %rsi
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    # y[k+half] = even - (tw*odd)
    movapd  %xmm0, %xmm2
    subsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm7, %xmm3
    movq    %rbx, %rsi
    addq    %rdx, %rsi
    movq    %rax, %rdi
    shlq    $4, %rdi               # half*16
    addq    %rdi, %rsi
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    incq    %rcx
    jmp     .Lcombine_loop
.Lcombine_done:

    # Restore stack
    movq    %r15, %rsp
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
