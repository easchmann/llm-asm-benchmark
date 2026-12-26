.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    #   RDI = n (long)
    #   RSI = a (const long *)
    #   RDX = out (long *)
    # n >= 1, a and out do not overlap

    mov     %rdx, %r8              # R8 = out (current output pointer)
    xor     %rax, %rax             # RAX = running sum = 0

    # Align input pointer RSI to 16 bytes if necessary
    test    $0xF, %rsi
    je      .Lvector_loop_entry    # Already 16-byte aligned

    # Scalar prologue: process first element to align RSI
    mov     (%rsi), %rdx           # Load a[0]
    add     %rax, %rdx             # Sum = 0 + a[0]
    mov     %rdx, (%r8)            # Store out[0]
    mov     %rdx, %rax             # RAX = running sum = a[0]
    add     $8, %rsi               # a++
    add     $8, %r8                # out++
    dec     %rdi                   # n--
    jz      .Lreturn               # If n was 1, done

    # RSI is now 16-byte aligned (was 8-byte misaligned, added 8)
.Lvector_loop_entry:
    cmp     $2, %rdi
    jb      .Lscalar_epilogue      # If n < 2, handle remaining 0 or 1 element

    .p2align 4
.Lvector_loop:
    # Vectorized loop: process 2 elements per iteration (128-bit load/store)
    # RDI >= 2, RSI 16-byte aligned, RAX = running sum
    movdqu  (%rsi), %xmm1          # Load 2 elements: [a[i+1], a[i]] (little-endian)
    movq    %rax, %xmm0            # XMM0 = [0, RAX]
    punpcklqdq %xmm0, %xmm0        # XMM0 = [RAX, RAX] (broadcast running sum)
    paddq   %xmm0, %xmm1           # XMM1 = [a[i+1]+RAX, a[i]+RAX]
    movq    %xmm1, %rax            # RAX = a[i]+RAX (low qword = out[i])
    movq    %rax, %xmm0            # XMM0 = [0, RAX] (new running sum in low qword)
    palignr $8, %xmm1, %xmm1       # XMM1 = [a[i]+RAX, a[i+1]+RAX] (swap qwords)
    paddq   %xmm0, %xmm1           # XMM1 = [out[i], out[i+1]]
    movdqu  %xmm1, (%r8)           # Store 2 results
    palignr $8, %xmm1, %xmm1       # XMM1 = [out[i+1], out[i]]
    movq    %xmm1, %rax            # RAX = out[i+1] (new running sum)
    add     $16, %rsi              # a += 2
    add     $16, %r8               # out += 2
    sub     $2, %rdi               # n -= 2
    cmp     $2, %rdi
    jae     .Lvector_loop

.Lscalar_epilogue:
    test    %rdi, %rdi
    jz      .Lreturn
    # One element remaining (RDI == 1)
    mov     (%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, (%r8)

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
