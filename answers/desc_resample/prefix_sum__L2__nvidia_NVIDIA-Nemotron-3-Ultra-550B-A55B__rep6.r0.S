.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     %rdi, %rcx            # rcx = n
    xor     %rax, %rax            # rax = running sum (carry) = 0
    cmp     $4, %rcx
    jl      .Lscalar              # if n < 4, handle with scalar code

.Lvector:
    vmovdqu (%rsi), %ymm0         # load 4 elements (a[i..i+3])
    vextracti128 $1, %ymm0, %xmm1 # xmm1 = high 2 elements (a[i+2], a[i+3])
    vextracti128 $0, %ymm0, %xmm0 # xmm0 = low 2 elements (a[i], a[i+1])

    # Inclusive prefix on low 2 elements (xmm0)
    vpxor   %xmm2, %xmm2, %xmm2
    vpalignr $8, %xmm2, %xmm0, %xmm2   # xmm2 = [0, a[i]]
    vpaddq  %xmm2, %xmm0, %xmm0        # xmm0 = [a[i], a[i]+a[i+1]]

    # Add running sum (carry) to both elements of low half
    vmovq   %rax, %xmm2
    vpermq  $0, %xmm2, %xmm2           # broadcast carry to both qwords
    vpaddq  %xmm2, %xmm0, %xmm0        # xmm0 = [carry+a[i], carry+a[i]+a[i+1]]

    # New carry = sum up to a[i+1] (high qword of xmm0)
    vpextrq $1, %xmm0, %rax

    # Inclusive prefix on high 2 elements (xmm1)
    vpxor   %xmm3, %xmm3, %xmm3
    vpalignr $8, %xmm3, %xmm1, %xmm3   # xmm3 = [0, a[i+2]]
    vpaddq  %xmm3, %xmm1, %xmm1        # xmm1 = [a[i+2], a[i+2]+a[i+3]]

    # Add new carry to both elements of high half
    vmovq   %rax, %xmm3
    vpermq  $0, %xmm3, %xmm3           # broadcast new carry
    vpaddq  %xmm3, %xmm1, %xmm1        # xmm1 = [carry+a[i+2], carry+a[i+2]+a[i+3]]

    # Final carry = sum up to a[i+3] (high qword of xmm1)
    vpextrq $1, %xmm1, %rax

    # Combine low and high halves back into ymm0
    vinserti128 $0, %xmm0, %ymm0, %ymm0
    vinserti128 $1, %xmm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)              # store 4 results

    add     $32, %rsi                  # advance a pointer
    add     $32, %rdx                  # advance out pointer
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lvector

.Lscalar:
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %r8                # load next element
    add     %r8, %rax                  # rax += element
    mov     %rax, (%rdx)               # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
