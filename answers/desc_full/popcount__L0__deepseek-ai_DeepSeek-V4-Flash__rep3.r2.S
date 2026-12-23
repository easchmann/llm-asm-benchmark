.text
.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    xor %rax, %rax               # i = 0

.Lloop:
    cmp %rdi, %rax               # i < n ?
    jge .Ldone

    # Check if we have at least 4 remaining
    mov %rdi, %rcx
    sub %rax, %rcx               # remaining = n - i
    cmp $4, %rcx
    jl  .Lscalar                 # handle tail with scalar code

    # Load 4 elements from a[i..i+3]
    vmovdqu (%rsi,%rax,8), %ymm0

    # Extract each 64-bit lane
    vextracti128 $0, %ymm0, %xmm1   # lanes 0,1
    vextracti128 $1, %ymm0, %xmm2   # lanes 2,3

    # Process lane 0
    vmovq %xmm1, %r8
    xor %r10d, %r10d
.Lpc_lane0:
    test %r8, %r8
    jz .Lpc_lane0_done
    lea -1(%r8), %rcx
    and %rcx, %r8
    inc %r10d
    jmp .Lpc_lane0
.Lpc_lane0_done:
    mov %r10d, (%rdx,%rax,8)      # counts[i] = popcount(lane0)

    # Process lane 1
    vpextrq $1, %xmm1, %r8
    xor %r10d, %r10d
.Lpc_lane1:
    test %r8, %r8
    jz .Lpc_lane1_done
    lea -1(%r8), %rcx
    and %rcx, %r8
    inc %r10d
    jmp .Lpc_lane1
.Lpc_lane1_done:
    mov %r10d, 8(%rdx,%rax,8)     # counts[i+1] = popcount(lane1)

    # Process lane 2
    vmovq %xmm2, %r8
    xor %r10d, %r10d
.Lpc_lane2:
    test %r8, %r8
    jz .Lpc_lane2_done
    lea -1(%r8), %rcx
    and %rcx, %r8
    inc %r10d
    jmp .Lpc_lane2
.Lpc_lane2_done:
    mov %r10d, 16(%rdx,%rax,8)    # counts[i+2] = popcount(lane2)

    # Process lane 3
    vpextrq $1, %xmm2, %r8
    xor %r10d, %r10d
.Lpc_lane3:
    test %r8, %r8
    jz .Lpc_lane3_done
    lea -1(%r8), %rcx
    and %rcx, %r8
    inc %r10d
    jmp .Lpc_lane3
.Lpc_lane3_done:
    mov %r10d, 24(%rdx,%rax,8)    # counts[i+3] = popcount(lane3)

    add $4, %rax
    jmp .Lloop

.Lscalar:
    # Process one element at a time
    mov (%rsi,%rax,8), %r8      # load a[i]
    xor %ecx, %ecx              # count = 0
.Lcount:
    test %r8, %r8
    jz  .Lstore
    lea -1(%r8), %r9
    and %r9, %r8
    inc %rcx
    jmp .Lcount
.Lstore:
    mov %rcx, (%rdx,%rax,8)     # counts[i] = count
    inc %rax
    jmp .Lloop

.Ldone:
    ret
