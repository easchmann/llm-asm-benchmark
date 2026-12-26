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
    # Recursive FFT using manual stack allocation.
    # We need:
    #   y_temp   : 16*n bytes
    #   even_x   : 16*(n/2) bytes
    #   odd_x    : 16*(n/2) bytes
    #   even_y   : 16*(n/2) bytes
    #   odd_y    : 16*(n/2) bytes
    
    # Save original stack pointer
    movq    %rsp, %r15
    
    # Allocate y_temp
    movq    %r14, %rax
    shlq    $4, %rax              # 16*n bytes
    subq    %rax, %rsp
    movq    %rsp, %r8             # y_temp pointer

    # Allocate even_x
    movq    %r14, %rax
    shrq    $1, %rax              # n/2
    shlq    $4, %rax              # 16*(n/2) bytes
    subq    %rax, %rsp
    movq    %rsp, %r9             # even_x

    # Allocate odd_x
    subq    %rax, %rsp
    movq    %rsp, %r10            # odd_x

    # Allocate even_y
    subq    %rax, %rsp
    movq    %rsp, %r11            # even_y

    # Allocate odd_y
    subq    %rax, %rsp
    movq    %rsp, %r12            # odd_y  (reuse r12 since x is already in rdx)

    # Now restore x pointer from rdx saved earlier
    movq    %rdx, %rsi            # save x in a safe place

    # Fill even/odd arrays from x
    # x[i] -> even_x[i/2] if i even, odd_x[(i-1)/2] if i odd
    # Actually simpler: iterate over j = 0..n/2-1
    movq    %r14, %rax
    shrq    $1, %rax              # half = n/2
    xorq    %rcx, %rcx            # j = 0
.Lfill_loop:
    cmpq    %rax, %rcx
    jge     .Lfill_done
    
    # even_x[j] = x[2*j]
    leaq    (%rsi,%rcx,16), %rdx  # x + 16*j
    leaq    (%r9,%rcx,16), %rdi   # even_x + 16*j
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)
    
    # odd_x[j] = x[2*j+1]
    leaq    (%r10,%rcx,16), %rdi  # odd_x + 16*j
    movsd   16(%rdx), %xmm0
    movsd   24(%rdx), %xmm1
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)
    
    incq    %rcx
    jmp     .Lfill_loop
.Lfill_done:

    # Recursive calls:
    # fft(n/2, tw, even_x, even_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi            # same tw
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

    # Load even[k] (re, im)
    leaq    (%r11,%rcx,16), %rsi
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    # Load odd[k]
    leaq    (%r12,%rcx,16), %rsi
    movsd   (%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    # Load tw[k]
    leaq    (%r13,%rcx,16), %rsi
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
    leaq    (%rbx,%rcx,16), %rsi
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    # y[k+half] = even - (tw*odd)
    movapd  %xmm0, %xmm2
    subsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm7, %xmm3
    leaq    (%rbx,%rcx,16), %rsi
    leaq    (%rsi,%rax,16), %rdi    # + half*16
    movsd   %xmm2, (%rdi)
    movsd   %xmm3, 8(%rdi)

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
