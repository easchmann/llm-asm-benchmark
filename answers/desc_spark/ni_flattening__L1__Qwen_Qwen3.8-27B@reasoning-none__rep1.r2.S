    .text
    .globl ni_flattening
    .type ni_flattening, @function

# Constants
    .section .rodata
    .align 8
    .LC0:            .double 1.0
    .LC1:            .double 0.0
    .LC2:            .double 1e-99
    .LC3:            .double 0.85
    .LC4:            .double 0.10
    .LC5:            .double 0.75
    .LC6:            .double 0.50
    .LC7:            .quad 0x3FFFFFFFFFFFFFFF   # Mask to clear sign bit for abs
    .section .text

ni_flattening:
    # System V: rdi = n, rsi = q, rdx = flat
    movq    %rdi, %rcx          # rcx = n
    movq    %rsi, %r10          # r10 = q
    movq    %rdx, %r11          # r11 = flat
    xorl    %eax, %eax          # rax = i = 0

    # Load mask for abs
    movq    .LC7(%rip), %xmm15   # xmm15 = 0x3FFFFFFFFFFFFFFF

.loop:
    cmpq    %rcx, %rax
    jge     .done

    # rdx = q + 7*i*8 = q + 56*i
    # We want cell i to start at q + (i+2)*56
    # So let's compute base = q + (i+2)*56
    # Actually, let's keep it simpler: let rdx point to the start of cell i
    # Cell i is at q + (i+2)*56
    movq    %rax, %rdx
    addq    $2, %rdx
    imulq   $56, %rdx
    addq    %r10, %rdx          # rdx = q + (i+2)*56 = start of cell i

    # Now offsets from rdx (start of cell i):
    # Cell i-2: rdx - 112
    # Cell i-1: rdx - 56
    # Cell i:   rdx
    # Cell i+1: rdx + 56
    # Cell i+2: rdx + 112

    # Within a cell:
    # 0: density (offset 0)
    # 1: x-velocity u (offset 8)
    # 2: y-velocity (offset 16)
    # 3: z-velocity (offset 24)
    # 4: pressure p (offset 32)
    # 5: gamma (offset 40)
    # 6: internal energy (offset 48)

    # p[i-1]: rdx - 56 + 32 = rdx - 24
    # p[i+1]: rdx + 56 + 32 = rdx + 88
    # p[i-2]: rdx - 112 + 32 = rdx - 80
    # p[i+2]: rdx + 112 + 32 = rdx + 144
    # p[i]:   rdx + 32
    # u[i]:   rdx + 8
    # u[i+1]: rdx + 56 + 8 = rdx + 64
    # gamma[i]: rdx + 40

    # Load p[i-1]
    movsd   -24(%rdx), %xmm0
    # Load p[i+1]
    movsd   88(%rdx), %xmm1
    # d1 = |p[i+1] - p[i-1]|
    subsd   %xmm0, %xmm1
    andpd   %xmm15, %xmm1       # abs(p[i+1] - p[i-1])
    movapd  %xmm1, %xmm5        # save d1

    # Load p[i-2]
    movsd   -80(%rdx), %xmm2
    # Load p[i+2]
    movsd   144(%rdx), %xmm3
    # d2 = |p[i+2] - p[i-2]|
    subsd   %xmm2, %xmm3
    andpd   %xmm15, %xmm3       # abs(p[i+2] - p[i-2])

    # denom = max(d2, 1e-99)
    movsd   .LC2(%rip), %xmm4
    maxsd   %xmm4, %xmm3        # xmm3 = max(d2, 1e-99)

    # b = d1 / denom
    movapd  %xmm5, %xmm0
    divsd   %xmm3, %xmm0        # xmm0 = b

    # Load gamma[i]
    movsd   40(%rdx), %xmm2
    # Load p[i]
    movsd   32(%rdx), %xmm3
    # gamma * p
    mulsd   %xmm3, %xmm2        # xmm2 = gamma[i] * p[i]

    # z = d1 / (gamma * p)
    movapd  %xmm5, %xmm1
    divsd   %xmm2, %xmm1        # xmm1 = z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # b in xmm0
    movsd   .LC3(%rip), %xmm3   # 0.85
    subsd   %xmm0, %xmm3        # 0.85 - b
    movsd   .LC4(%rip), %xmm2   # 0.10
    divsd   %xmm2, %xmm3        # (0.85 - b) / 0.10

    # min(1, (0.85 - b) / 0.10)
    movsd   .LC0(%rip), %xmm0   # 1.0
    minsd   %xmm3, %xmm0        # min(1, ...)

    # max(0, min(1, ...))
    movsd   .LC1(%rip), %xmm2   # 0.0
    maxsd   %xmm0, %xmm2        # xmm2 = a

    # Load u[i]
    movsd   8(%rdx), %xmm3
    # Load u[i+1]
    movsd   64(%rdx), %xmm4

    # Compare u[i+1] < u[i]
    # cmpsd %xmm3, %xmm4 sets flags based on xmm4 < xmm3
    # Actually, cmpsd src, dst does dst < src? Let me check.
    # cmpsd %a, %b does b < a? No.
    # From Intel: cmpsd m, r does r < m? 
    # Actually: cmpsd src, dst: compares dst and src. Sets flags as if dst - src.
    # So if we want to check u[i+1] < u[i]:
    # We want to check xmm4 < xmm3 (where xmm4=u[i+1], xmm3=u[i])
    # cmpsd %xmm4, %xmm3 does xmm3 - xmm4, sets flags
    # If xmm4 < xmm3, then xmm3 - xmm4 > 0, so CF=0
    # We want to branch if u[i+1] < u[i], i.e., xmm4 < xmm3
    # That's when CF=0, so we jump if not CF... wait.
    # Let's use ucomisd instead for clarity.
    # ucomisd %xmm3, %xmm4: compares xmm4 and xmm3.
    # Sets CF if xmm4 < xmm3 (unordered or less)
    # Actually ucomisd: CF=1 if src < dst or unordered.
    # ucomisd %xmm3, %xmm4: src=xmm3, dst=xmm4. CF=1 if xmm3 < xmm4.
    # We want u[i+1] < u[i], i.e., xmm4 < xmm3.
    # So we want xmm3 > xmm4, which is ucomisd %xmm4, %xmm3 gives CF=0 if xmm4 >= xmm3.
    # This is getting confusing. Let's just use a different approach.
    
    # Let's load u[i+1] into xmm6 and u[i] into xmm7 to be clear
    movsd   64(%rdx), %xmm6     # u[i+1]
    movsd   8(%rdx), %xmm7      # u[i]
    
    # Check if u[i+1] < u[i], i.e., xmm6 < xmm7
    # ucomisd %xmm7, %xmm6: compares xmm6 with xmm7
    # CF=1 if xmm6 < xmm7 (or unordered)
    ucomisd %xmm7, %xmm6
    jae     .no_flow            # if xmm6 >= xmm7 (CF=0), jump

    # f = max(a, min(1, (0.75 - z) / 0.50))
    # z in xmm1
    movsd   .LC5(%rip), %xmm0   # 0.75
    subsd   %xmm1, %xmm0        # 0.75 - z
    movsd   .LC6(%rip), %xmm3   # 0.50
    divsd   %xmm3, %xmm0        # (0.75 - z) / 0.50

    # min(1, (0.75 - z) / 0.50)
    movsd   .LC0(%rip), %xmm4   # 1.0
    minsd   %xmm0, %xmm4        # min(1, ...)

    # max(a, min(1, ...))
    # a in xmm2
    maxsd   %xmm4, %xmm2        # xmm2 = f = max(a, min(1, ...))
    jmp     .store_f

.no_flow:
    # f = 1.0
    movsd   .LC0(%rip), %xmm2

.store_f:
    # flat[i] = min(1, f)
    # f in xmm2
    movsd   .LC0(%rip), %xmm3   # 1.0
    minsd   %xmm2, %xmm3        # min(1, f)

    # Store to flat + 8*i
    movq    %rax, %rdx
    salq    $3, %rdx
    addq    %r11, %rdx
    movsd   %xmm3, (%rdx)

    incq    %rax
    jmp     .loop

.done:
    ret
    .size ni_flattening, .-ni_flattening
