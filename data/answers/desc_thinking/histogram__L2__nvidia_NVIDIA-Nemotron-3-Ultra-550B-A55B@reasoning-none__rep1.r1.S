.section .text
.global histogram
.type histogram, @function
histogram:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Move arguments to callee-saved registers for preservation
    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r14        # r14 = data
    movq    %rdx, %r13        # r13 = nbins
    movq    %rcx, %r12        # r12 = hist

    # Initialize histogram to zero using rep stosq
    testq   %r13, %r13
    jle     .Ldone_init       # nbins <= 0 (should not happen per constraints)
    xorl    %eax, %eax        # value 0
    movq    %r12, %rdi        # rdi = hist (destination)
    movq    %r13, %rcx        # rcx = nbins (count)
    rep stosq                 # Zero hist[0..nbins-1]

.Ldone_init:
    # Check if there are any data elements to process
    testq   %r15, %r15
    jle     .Ldone            # n <= 0 (should not happen per constraints)

    # Main loop: process data elements
    movq    %r15, %rcx        # rcx = n (loop counter)
    movq    %r14, %rsi        # rsi = data pointer (source)

.Lscalar_loop:
    # Load data element
    movq    (%rsi), %rax      # rax = data[i]
    # Increment histogram bin
    incl    (%r12,%rax,8)     # hist[data[i]]++
    # Advance pointer
    addq    $8, %rsi          # data += 1
    # Decrement counter and loop
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    # Clean up vector state (good practice even if no AVX used)
    vzeroupper

    # Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size histogram, .-histogram
