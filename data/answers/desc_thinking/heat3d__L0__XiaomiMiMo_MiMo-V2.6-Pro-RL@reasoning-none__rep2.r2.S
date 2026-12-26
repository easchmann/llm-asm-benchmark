.text
.globl heat3d

# System V: edi = tsteps, esi = n, rdx = A, rcx = B
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Strides
    leaq    (,%r13,8), %r11     # r11 = n*8     (j-stride in bytes)
    imulq   %r13, %r11          # r11 = n*n*8   (i-stride in bytes)

    movq    %r13, %rax
    subq    $2, %rax            # rax = n-2
    movq    %rax, %rbx          # rbx = n-2, loop bound

    testq   %r12, %r12
    jle     .done

.tloop:
    # Pass 1: B = f(A);  src = A (r14), dst = B (r15)
    movq    %r14, %rdi
    movq    %r15, %rsi
    call    .dopass

    # Pass 2: A = f(B);  src = B (r15), dst = A (r14)
    movq    %r15, %rdi
    movq    %r14, %rsi
    call    .dopass

    decq    %r12
    jg      .tloop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# .dopass(rdi = src base, rsi = dst base)
# r13 = n, r11 = i-stride in bytes (n*n*8), rbx = n-2
# We'll compute j-stride inside as n*8.
# Preserved registers used here: rbp (j>i offset), r8, r9 (pointers).
# Since we are a sibling internal function, we can freely use all caller-saved
# regs; we only push rbp/rbx to be safe (already in callee-saved from caller).

.dopass:
    # Parameters
    # rdi = src
    # rsi = dst
    # r13 = n
    # r11 = i-stride
    # rbx = n-2

    # compute j-stride = n*8 in %r10
    leaq    (,%r13,8), %r10     # r10 = n*8

    movq    %rbx, %r8
    addq    $1, %r8             # r8 = n-1

    # i = 1
    movq    $1, %r9
.iloop:
    cmpq    %rbx, %r9
    jg      .idone

    # j = 1
    movq    $1, %rbp
.jloop:
    cmpq    %rbx, %rbp
    jg      .jdone

    # Compute byte offset for (i, j, 0) = i*(n*n*8) + j*(n*8)
    # Offsets in bytes:
    #   i_off = i * r11
    #   j_off = j * r10
    movq    %r9, %rax
    imulq   %r11, %rax          # i*n*n*8
    movq    %rbp, %rcx
    imulq   %r10, %rcx          # j*n*8
    addq    %rcx, %rax          # rax = byte offset of (i,j,0)

    # pointers
    leaq    (%rdi,%rax), %r14   # src_ptr at (i,j,0)
    addq    $8, %r14            # src_ptr at (i,j,1)
    leaq    (%rsi,%rax), %r15   # dst_ptr at (i,j,0)
    addq    $8, %r15            # dst_ptr at (i,j,1)

    # k = 1
    movq    $1, %rcx
.kloop:
    cmpq    %rbx, %rcx
    jg      .kdone

    # r14 points to src[i,j,k]
    # r15 points to dst[i,j,k]

    # Load center
    movsd   (%r14), %xmm0       # c = A[i,j,k]

    # i neighbors
    movsd   -(%r14,%r11), %xmm1 # A[i-1,j,k]  (r14 - r11)
    addsd   (%r14,%r11), %xmm1  # + A[i+1,j,k]
    addsd   %xmm1, %xmm1        # 2*(A[i-1]+A[i+1])? No—keep as sum

    # Actually we want:
    # 0.125*(A[i+1] - 2*A[i,j,k] + A[i-1]) +
    # 0.125*(A[j+1] - 2*A[i,j,k] + A[j-1]) +
    # 0.125*(A[k+1] - 2*A[i,j,k] + A[k-1]) +
    # A[i,j,k]
    # = 0.125*(A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]) + A[i,j,k]*(1 - 6*0.125)
    # = 0.125*(sum neighbors) + 0.25 * center

    # Sum neighbors
    movsd   (%r14,%r11), %xmm1  # A[i+1,j,k]
    addsd   -8(%r14,%r11), %xmm1 # scratch; wrong—use explicit addressing

Let me restart the inner k-loop body carefully.

I apologize for the confusion; the plan above is getting muddled mid-stream. Let me write the whole thing cleanly now.

