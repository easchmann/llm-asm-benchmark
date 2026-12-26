    .globl histogram
    .type histogram, @function

histogram:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    push    %rbp
    mov     %rsp, %rbp
    sub     $48, %rsp          # 6 callee-saved regs * 8 bytes = 48

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12        # r12 = n
    mov     %rsi, %r13        # r13 = data pointer
    mov     %rcx, %r14        # r14 = hist base (keep this safe)
    mov     %rdx, %r15        # r15 = nbins

    # --- Step 1: Zero hist[0..nbins-1] ---
    # Use a separate pointer for zeroing, keep r14 as hist base
    mov     %r14, %r8         # r8 = zeroing pointer (caller-saved, ok for temp)
    
    cmp     $2, %r15
    jl      .Lzero_scalar_only

    # Vector path: zero 2 longs (16 bytes) at a time
    xorps   %xmm0, %xmm0
    mov     %r15, %rax
    shr     $1, %rax          # rax = nbins / 2

.Lzero_vec_loop:
    movdqu  %xmm0, (%r8)
    add     $16, %r8
    dec     %rax
    jne     .Lzero_vec_loop

    # Handle odd remainder
    mov     %r15, %rax
    test    $1, %rax
    jz      .Lzero_done
    movq    $0, (%r8)

    jmp     .Lzero_done

.Lzero_scalar_only:
    test    %r15, %r15
    jle     .Lzero_done
.Lzero_scalar_loop:
    movq    $0, (%r8)
    add     $8, %r8
    dec     %r15
    jne     .Lzero_scalar_loop

.Lzero_done:
    # r14 still holds the original hist base

    # --- Step 2: Histogram loop ---
    test    %r12, %r12
    jle     .Lepilogue

.Lhist_loop:
    mov     (%r13), %rbx      # rbx = data[i] (bin index)
    lea     (%r14, %rbx, 8), %rax
    lock
    addq    $1, (%rax)        # hist[data[i]]++
    add     $8, %r13          # data++
    dec     %r12              # n--
    jne     .Lhist_loop

.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    leave
    ret

    .size histogram, .-histogram
