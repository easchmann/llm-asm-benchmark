    .globl histogram
    .type histogram, @function

histogram:
    push %r15
    push %r14
    push %r13
    push %r12

    mov  %rdi, %r12     # r12 = n
    mov  %rsi, %r13     # r13 = data
    mov  %rdx, %r14     # r14 = nbins
    mov  %rcx, %r15     # r15 = hist

    # --- Zero hist[0 .. nbins-1] ---
    pxor %xmm0, %xmm0
    mov  %r14, %rcx
    shr  $1, %rcx       # rcx = nbins / 2 (number of 16-byte chunks)
    mov  %r15, %rax     # rax = pointer into hist
zero_loop:
    test %rcx, %rcx
    jz   zero_remainder
    movdqu %xmm0, (%rax)
    addq $16, %rax
    decq %rcx
    jmp  zero_loop
zero_remainder:
    test $1, %r14       # odd number of elements?
    jz   zero_done
    movq $0, (%rax)
zero_done:

    # --- Main counting loop (unrolled by 4) ---
    mov  %r12, %rax
    andq $~3, %rax      # rax = n & ~3
    xor  %rsi, %rsi     # rsi = index
main_loop:
    cmpq %rax, %rsi
    jge  main_done
    movq  (%r13,%rsi,8), %rdx
    movq  8(%r13,%rsi,8), %r8
    movq  16(%r13,%rsi,8), %r9
    movq  24(%r13,%rsi,8), %r10
    incq  (%r15,%rdx,8)
    incq  (%r15,%r8,8)
    incq  (%r15,%r9,8)
    incq  (%r15,%r10,8)
    addq  $4, %rsi
    jmp  main_loop
main_done:

    # --- Tail: remaining 0–3 elements ---
tail_loop:
    cmpq %r12, %rsi
    jge  tail_done
    movq (%r13,%rsi,8), %rax
    incq (%r15,%rax,8)
    incq %rsi
    jmp  tail_loop
tail_done:

    pop  %r12
    pop  %r13
    pop  %r14
    pop  %r15
    ret
