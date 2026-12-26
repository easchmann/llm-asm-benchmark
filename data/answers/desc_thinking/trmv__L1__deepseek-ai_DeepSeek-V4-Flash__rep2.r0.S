    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r8          # save n
    mov     %rsi, %r9          # save L
    mov     %rdx, %r10         # save x
    mov     %rcx, %r11         # save y

    # Handle scalar case n=1 specially
    cmp     $1, %r8
    jne     .Ln_greater_than_1

    # n == 1: just compute y[0] = L[0]*x[0]
    movsd   (%r9), %xmm0
    mulsd   (%r10), %xmm0
    movsd   %xmm0, (%r11)
    jmp     .Ldone

.Ln_greater_than_1:
    xor     %r12, %r12         # i = 0

.Louter_loop:
    mov     %r12, %r13         # j = 0
    xor     %xmm0, %xmm0       # sum = 0

    # Compute address of row i: L + i*n + j*8
    imul    %r8, %r12          # i*n
    mov     %r9, %rax          # row_start = L base
    lea     (%rax,%r12,8), %r14  # L + i*n*8 (since double = 8 bytes)

    # Process column j loop - will use AVX2 for 4 elements at a time
    mov     %r8, %rax          # n from r8
    mov     %r13, %rbx         # j

    # Handle 4 elements at a time when possible
    mov     %rbx, %rcx
    add     $4, %rcx
    cmp     %rax, %rcx
    jg      .Lscalar_loop      # if j+4 > n, scalar loop

    .Lvector_loop:
        # Load 4 values from L: L[i][j..j+3]
        mov     %rbx, %rdx
        shl     $3, %rdx        # j*8
        vmovupd (%r14,%rdx), %ymm1  # Load 4 L values

        # Load 4 values from x: x[j..j+3]
        lea     (%r10), %rsi
        add     %rdx, %rsi
        vmovupd (%rsi), %ymm2   # Load 4 x values

        # Multiply and add to sum
        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        # Advance j by 4
        add     $4, %rbx
        mov     %rbx, %rcx
        add     $4, %rcx
        cmp     %rax, %rcx
        jle     .Lvector_loop   # continue if j+4 <= n

    # Reduce ymm0 (4 doubles) to sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpshufd $0x4E, %xmm0, %xmm1  # swap high/low
    vaddpd  %xmm0, %xmm1, %xmm0
    vpshufd $0xB1, %xmm0, %xmm1  # swap high/low again
    vaddpd  %xmm0, %xmm1, %xmm0

.Lscalar_loop:
    # Process remaining scalar elements
    cmp     %rbx, %r8
    jge     .Lhave_j           # if j < n

.Lhave_j:
    cmp     %rbx, %r8
    jle     .Lstore_result     # if j >= n, we're done

.Lscalar:
    # Load L[i*8 + j*8]
    mov     %rbx, %rdx
    shl     $3, %rdx
    movsd   (%r14,%rdx), %xmm1
    # Load x[j]
    mov     %r10, %rcx
    add     %rdx, %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rbx
    cmp     %rbx, %r8
    jg      .Lscalar

.Lstore_result:
    # Store sum to y[i]
    mov     %r12, %rdx
    mov     %r11, %rsi
    add     %rdx, %rsi        # then scale by 8 later
    shl     $3, %rdx
    movsd   %xmm0, (%r11,%rdx)

    # Restore original i
    xor     %edx, %edx
    mov     %r8, %rax
    imul    %r12, %rax
    xor     %r12, %r12
    mov     %rax, %r12

    # Increment i
    inc     %r12

    # Reset row pointer for next iteration
    cmp     %r12, %r8
    jg      .Louter_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   trmv, .-trmv
